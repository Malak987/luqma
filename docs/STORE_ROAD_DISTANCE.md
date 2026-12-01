# Luqma delivery road distance

The catalog sends the selected delivery address and the page's store coordinates to a first-party Luqma HTTPS service. It accepts a store only when the service confirms a Google Routes traffic-aware driving distance of at most 5,000 meters from that store to the delivery address. Missing routes and stores without coordinates are excluded. If the service cannot be reached or is unconfigured, the catalog reports a load failure.

## Service configuration

- Host the WSGI application `tool.store_routes_service:application` on a Luqma-controlled HTTPS host. Expose `POST /store-route-distances`, forward the Authorization header, and apply authenticated quota limits at the host.
- Set `GOOGLE_ROUTES_API_KEY` as a server secret scoped to the Google Routes API. The adapter validates Luqma sessions against the existing profile API before requesting Google's route matrix.
- Configure the Flutter build with `--dart-define=LUQMA_ROUTES_URL=https://<luqma-host>/store-route-distances`. Use a Luqma-controlled URL because authenticated requests carry the session token. The Google key is never passed to Flutter.

An existing Luqma service can implement the same contract instead. It takes a JSON object with `deliveryAddress` and `stores`, a list of up to 25 points. Each point has numeric `latitude` and `longitude`. It responds with `{"distanceMeters":[5000,null]}`, one element per supplied store in the original order. Null denotes an unavailable route. Upstream service failure is returned as an HTTP error so the app can offer retry.

Google documentation: [Compute Route Matrix](https://developers.google.com/maps/documentation/routes/compute_route_matrix).
