# Luqma delivery road distance

By default, Home, search and category listings use a geographic radius of 5,000 meters around the selected delivery address. The app calculates the great-circle distance from the store coordinates on the device. The radius includes its boundary and excludes stores with missing or invalid coordinates. It needs no routing service and works when the catalog returns a null `distanceKm`. Road layout and traffic can make the driving route longer.

With a configured Luqma routing service, the app uses road distances for that page. A successful response can exclude a store with no available route. If the routing service is unavailable, the app uses the geographic radius for the page. Errors fetching the catalog itself still reach the existing retry flow.

## Optional road-distance configuration

- Host the WSGI application `tool.store_routes_service:application` on a Luqma-controlled HTTPS host. Expose `POST /store-route-distances`, forward the Authorization header, and apply authenticated quota limits at the host.
- Set `GOOGLE_ROUTES_API_KEY` as a server secret scoped to the Google Routes API. The adapter validates Luqma sessions against the existing profile API before requesting Google's route matrix.
- Configure the Flutter build with `--dart-define=LUQMA_ROUTES_URL=https://<luqma-host>/store-route-distances`. Use a Luqma-controlled URL because authenticated requests carry the session token. The Google key is never passed to Flutter.

An existing Luqma service can implement the same contract instead. It takes a JSON object with `deliveryAddress` and `stores`, a list of up to 25 points. Each point has numeric `latitude` and `longitude`. It responds with `{"distanceMeters":[5000,null]}`, one element per supplied store in the original order. Null denotes an unavailable route. An upstream service failure returns an HTTP error and triggers the geographic fallback.

Google documentation: [Compute Route Matrix](https://developers.google.com/maps/documentation/routes/compute_route_matrix).

For order tracking, the adapter also returns a parallel `durationSeconds` array
from Google's traffic-aware driving duration. Deploy the updated adapter before
testing delivery times. Older adapters that only return distances still support
catalog filtering. The customer screen requests travel time at Ready or On the
way, using the store and the order's confirmed address ID. The estimate card
shows the road distance and traffic-aware drive time from the same route.
Both values are required before showing an estimate. While tracking a
transition to Ready, the screen can estimate arrival from the time it first
observed that transition. The orders contract has no authoritative Ready
timestamp or courier coordinates. Reopening the screen therefore shows the
estimated full trip duration when available.
