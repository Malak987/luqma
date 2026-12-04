"""WSGI adapter for Luqma store-to-address Google driving distances."""

import json
import math
import os
from urllib.error import HTTPError, URLError
from urllib.request import HTTPRedirectHandler, Request, build_opener

PROFILE_URL = "https://luqma-api.runasp.net/api/Account/GetProfile"
GOOGLE_URL = "https://routes.googleapis.com/distanceMatrix/v2:computeRouteMatrix"
MAX_STORES = 25
MAX_BODY_BYTES = 8192


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


opener = build_opener(NoRedirect())


def coordinates(value):
    if not isinstance(value, dict):
        raise ValueError("Invalid coordinates")
    latitude, longitude = value.get("latitude"), value.get("longitude")
    if not (
        type(latitude) in (int, float)
        and type(longitude) in (int, float)
        and -90 <= latitude <= 90
        and -180 <= longitude <= 180
        and math.isfinite(latitude)
        and math.isfinite(longitude)
        and (latitude != 0 or longitude != 0)
    ):
        raise ValueError("Invalid coordinates")
    return {"latitude": latitude, "longitude": longitude}


def waypoint(location):
    return {"waypoint": {"location": {"latLng": location}}}


def authenticated(authorization):
    request = Request(PROFILE_URL, headers={
        "Authorization": authorization,
        "Accept": "application/json",
    })
    try:
        with opener.open(request, timeout=6) as response:
            profile = json.load(response)
    except HTTPError as error:
        if error.code in (401, 403):
            return False
        raise
    return isinstance(profile, dict) and profile.get("isSucceeded") is True


def driving_routes(stores, address, key):
    payload = {
        "origins": [waypoint(store) for store in stores],
        "destinations": [waypoint(address)],
        "travelMode": "DRIVE",
        "routingPreference": "TRAFFIC_AWARE",
    }
    request = Request(GOOGLE_URL, data=json.dumps(payload).encode(), headers={
        "Content-Type": "application/json",
        "X-Goog-Api-Key": key,
        "X-Goog-FieldMask": "originIndex,destinationIndex,status,condition,distanceMeters,duration",
    })
    with opener.open(request, timeout=10) as response:
        elements = json.load(response)
    if not isinstance(elements, list):
        raise ValueError("Invalid Google Routes response")
    result = [None] * len(stores)
    seconds = [None] * len(stores)
    indices = set()
    for element in elements:
        index = element.get("originIndex", 0)
        if type(index) is not int or not 0 <= index < len(stores) or index in indices:
            raise ValueError("Invalid Google Routes origin")
        if element.get("destinationIndex", 0) != 0:
            raise ValueError("Invalid Google Routes destination")
        indices.add(index)
        condition = element.get("condition")
        code = element.get("status", {}).get("code", 0)
        if condition == "ROUTE_NOT_FOUND":
            continue
        if code != 0 or condition != "ROUTE_EXISTS":
            raise ValueError("Google Routes could not evaluate an origin")
        meters = element.get("distanceMeters")
        if type(meters) is not int or meters < 0:
            raise ValueError("Invalid Google Routes distance")
        result[index] = meters
        duration = element.get("duration")
        if isinstance(duration, str) and duration.endswith("s"):
            value = float(duration[:-1])
            if math.isfinite(value) and value >= 0:
                seconds[index] = math.ceil(value)
    if len(indices) != len(stores):
        raise ValueError("Incomplete Google Routes response")
    return {"distanceMeters": result, "durationSeconds": seconds}


def application(environ, start_response):
    def respond(status, body):
        start_response(status, [
            ("Content-Type", "application/json"),
            ("Cache-Control", "no-store"),
        ])
        return [json.dumps(body).encode()]

    if environ["PATH_INFO"] != "/store-route-distances":
        return respond("404 Not Found", {"error": "not_found"})
    if environ["REQUEST_METHOD"] != "POST":
        return respond("405 Method Not Allowed", {"error": "method_not_allowed"})
    authorization = environ.get("HTTP_AUTHORIZATION", "")
    if not authorization.startswith("Bearer ") or len(authorization) <= 7:
        return respond("401 Unauthorized", {"error": "authentication_required"})
    key = os.environ.get("GOOGLE_ROUTES_API_KEY")
    if not key:
        return respond("503 Service Unavailable", {"error": "routes_unavailable"})

    try:
        length = int(environ.get("CONTENT_LENGTH") or 0)
        if not 0 < length <= MAX_BODY_BYTES:
            raise ValueError("Invalid content length")
        body = json.loads(environ["wsgi.input"].read(length))
        address = coordinates(body["deliveryAddress"])
        stores = body["stores"]
        if not isinstance(stores, list) or not 1 <= len(stores) <= MAX_STORES:
            raise ValueError("Invalid store count")
        stores = [coordinates(store) for store in stores]
    except (KeyError, TypeError, ValueError):
        return respond("400 Bad Request", {"error": "invalid_coordinates"})

    try:
        if not authenticated(authorization):
            return respond("401 Unauthorized", {"error": "invalid_session"})
        return respond("200 OK", driving_routes(stores, address, key))
    except (URLError, OSError, TypeError, AttributeError, ValueError):
        return respond("502 Bad Gateway", {"error": "routes_unavailable"})
