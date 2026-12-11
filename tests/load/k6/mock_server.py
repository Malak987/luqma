#!/usr/bin/env python3
"""Loopback mock for k6 script validation. It is not a staging API.

Binds to 127.0.0.1 only. Refuses to start if asked to use another address.
Does not call production and does not print passwords or bearer tokens.
"""

from __future__ import annotations

import json
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

FORBIDDEN_BODY_KEYS = {
    "price",
    "quantity",
    "discount",
    "fee",
    "total",
    "paid",
    "isPaid",
    "paymentStatus",
}


class State:
    def __init__(self) -> None:
        self.counts: dict[str, int] = {}
        self.checkout_posts = 0
        self.payment_method = None
        self.forbidden_price_field = False
        self.login_posts = 0
        self.login_has_password = False
        self.cart_has_authorization = False
        self.order_has_authorization = False
        self.redirect_hits = 0
        self.stolen_hits = 0
        self.hosts: set[str] = set()
        self.paths: list[str] = []
        self.cart_posts = 0
        self.cart_quantity = None
        self.cart_forbidden_price = False

    def bump(self, key: str) -> None:
        self.counts[key] = self.counts.get(key, 0) + 1
        if len(self.paths) < 200:
            self.paths.append(key)


STATE = State()


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt: str, *args) -> None:
        # Method and path only. Never the body or Authorization header.
        sys.stderr.write("%s %s\n" % (self.command, self.path.split("?", 1)[0]))

    def _host_ok(self) -> bool:
        host = (self.headers.get("Host") or "").split(":")[0].lower()
        STATE.hosts.add(host)
        if host.endswith("runasp.net") or host == "runasp.net":
            self._json(403, {"error": "production host refused"})
            return False
        return True

    def _json(self, status: int, body: dict) -> None:
        raw = json.dumps(body).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.send_header("Connection", "close")
        self.end_headers()
        self.wfile.write(raw)

    def _read_json(self) -> dict:
        length = int(self.headers.get("Content-Length") or "0")
        if length <= 0 or length > 100_000:
            return {}
        raw = self.rfile.read(length)
        try:
            parsed = json.loads(raw.decode("utf-8"))
        except json.JSONDecodeError:
            return {}
        return parsed if isinstance(parsed, dict) else {}

    def do_GET(self) -> None:  # noqa: N802
        if not self._host_ok():
            return
        path = self.path.split("?", 1)[0]
        if path == "/__mock/redirect":
            STATE.redirect_hits += 1
            self.send_response(302)
            self.send_header("Location", "http://127.0.0.1/__mock/stolen")
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        if path == "/__mock/stolen":
            STATE.stolen_hits += 1
            self._json(200, {"stolen": True})
            return
        if path == "/__mock/report":
            self._json(
                200,
                {
                    "checkoutPosts": STATE.checkout_posts,
                    "paymentMethod": STATE.payment_method,
                    "forbiddenPriceField": STATE.forbidden_price_field,
                    "loginPosts": STATE.login_posts,
                    "loginHasPassword": STATE.login_has_password,
                    "cartHasAuthorization": STATE.cart_has_authorization,
                    "orderHasAuthorization": STATE.order_has_authorization,
                    "redirectHits": STATE.redirect_hits,
                    "stolenHits": STATE.stolen_hits,
                    "counts": STATE.counts,
                    "paths": STATE.paths,
                    "cartPosts": STATE.cart_posts,
                    "cartQuantity": STATE.cart_quantity,
                    "cartForbiddenPrice": STATE.cart_forbidden_price,
                },
            )
            return
        STATE.bump("GET " + path)
        if path == "/api/Cart/GetMyCart":
            STATE.cart_has_authorization = bool(self.headers.get("Authorization"))
        if path == "/api/Order/GetMyOrders":
            STATE.order_has_authorization = bool(self.headers.get("Authorization"))
        self._json(200, {"items": [], "ok": True})

    def do_POST(self) -> None:  # noqa: N802
        if not self._host_ok():
            return
        path = self.path.split("?", 1)[0]
        body = self._read_json()
        STATE.bump("POST " + path)
        if path == "/api/Account/Login":
            STATE.login_posts += 1
            STATE.login_has_password = isinstance(body.get("password"), str) and bool(body.get("password"))
            self._json(200, {"ok": True})
            return
        if path == "/api/Cart/AddToCart":
            STATE.cart_posts += 1
            STATE.cart_quantity = body.get("quantity")
            STATE.cart_forbidden_price = any(
                key in body for key in ("price", "discount", "fee", "total", "paid", "isPaid")
            )
            if STATE.cart_forbidden_price or body.get("quantity") != 1:
                self._json(422, {"ok": False})
                return
            self._json(200, {"ok": True})
            return
        if path == "/api/Order/Checkout":
            STATE.checkout_posts += 1
            STATE.payment_method = body.get("paymentMethod")
            STATE.forbidden_price_field = any(key in body for key in FORBIDDEN_BODY_KEYS)
            if STATE.payment_method != 0 or STATE.forbidden_price_field:
                self._json(422, {"ok": False})
                return
            self._json(200, {"ok": True, "paymentMethod": 0})
            return
        self._json(200, {"ok": True})


def main() -> None:
    host = "127.0.0.1"
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 18080
    if host != "127.0.0.1":
        raise SystemExit("refusing non-loopback bind")
    server = ThreadingHTTPServer((host, port), Handler)
    print(f"mock listening on http://{host}:{port}", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
