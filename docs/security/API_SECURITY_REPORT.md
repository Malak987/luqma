# API security report

Review date: 2026-12-10. The client origin is `https://luqma-api.runasp.net`.

No authenticated attack, checkout, price-tampering request, or load test was sent to production. The live checks below are read-only observations of public responses, plus one empty login POST used only to see whether that route redirected.

## Transport observed

| Check | Result |
| --- | --- |
| TLS version and cipher | TLS 1.3, `TLS_AES_256_GCM_SHA384` |
| Certificate | Let's Encrypt leaf `CN=*.runasp.net`, issued 2026-12-04, expires 2027-03-04 |
| Certificate scope | Wildcard for the shared host, not a Luqma-owned name |
| `GET /api/MainCategory/GetAll` | 200, `Content-Type: application/json` |
| Port 80 | 307 to `https://luqma-api.runasp.net/` |
| Redirects on sampled API routes | None. `MainCategory/GetAll`, `Cuisine/GetAll`, `Store/GetAll`, and `Offer/GetAll` returned 200. `MenuCategory/GetAll` without a store id returned 400. `POST /api/Account/Login` with an empty JSON object returned 401 and no `Location` header. |

Response headers on the category request were `Transfer-Encoding`, `Content-Type`, `X-Powered-By: ASP.NET`, and `Date`. The following were absent from that response:

- `Strict-Transport-Security`
- `X-Content-Type-Options`
- `Content-Security-Policy`
- `X-Frame-Options`
- a cache policy for authenticated responses (this particular response is a public catalog)

## Published contract

`GET /swagger/index.html` and `GET /swagger/v1/swagger.json` both returned 200. The document is OpenAPI 3.0.1, title `Luqma.api`, 95 paths. A bearer JWT scheme is declared globally. No operation overrides that declaration, but the unauthenticated category request still returned 200. The document is therefore not evidence that every route requires a token, and it is not evidence that a customer token is refused by an admin route.

`POST /api/Order/Checkout` publishes `CreateOrderRequest` with only:

- `orderType` (integer enum 0, 1, 2)
- `paymentMethod` (integer enum 0, 1)
- `addressId`
- `tableId`
- `offerCode`
- `notes`

There is no price, quantity, discount, delivery-fee, paid, or idempotency field in that schema. No schema in the document exposed a property whose name contained `paid`, `isPaid`, `paymentStatus`, or `idempot`. That supports the client contract. It does not prove the server ignores extra JSON fields or recomputes totals. That behavior is NOT TESTED.

`PUT /api/Order/UpdateStatus/{id}` publishes `status` and `deliveryDriverId`. Whether a customer token can call it is NOT TESTED.

No `/health`, `/healthz`, or `/api/health` route answered. All three returned 404.

## Client network behavior

Implemented in this branch, and covered by `test/security/api_transport_security_test.dart`:

- The configured base URL must be HTTPS and must not contain credentials.
- The production Dio client does not follow redirects.
- Requests whose URI is not HTTPS on the configured host are rejected before send, and any `Authorization` header on that rejected options object is removed.
- Checkout and other non-idempotent POSTs are not retried after a receive timeout.
- Checkout also sets `disableRetry`, so it is not retried on a connection timeout either.
- Safe GETs may be retried at most twice, with exponential backoff and up to 250 ms of jitter, capped near 8 seconds.
- Release diagnostics do not build the log string, and bearer values are redacted if a debug log is emitted.

Not implemented, on purpose:

- Certificate pinning. The live certificate is a shared-hosting wildcard that rotates about every 90 days. Pinning it would not bind the app to Luqma, and a rotation would lock customers out. Pin only after the API moves to a name the team controls, with a current pin and a backup pin. `tool/security/compute_tls_pins.sh` refuses to print pins for `*.runasp.net`.
- A custom security header on every request. An unknown header is not a control, and a strict gateway could reject it.
- An idempotency header. The published checkout schema does not define one. Sending a field the server does not honor would look like protection without providing it.

## Findings

### High — public API description

`/swagger/index.html` and `/swagger/v1/swagger.json` are reachable without authentication. The spec lists account administration, commission changes, driver management, catalog mutation, and order-status updates beside customer routes.

Impact: an attacker does not need to reverse engineer the app to learn the route map. This does not by itself grant access.

Status: observed. Not fixed in this repository, because the spec is served by the API host. Implementation status: open, backend.

### High — authorization map is unverified

The spec says bearer auth is global, but a public catalog route answered without a token. Customer-token access to `GetAllUsers`, `ArchiveUser`, `GetUserById`, `Order/GetAll`, `Order/UpdateStatus`, `Commission/UpdateRate`, and the other mutation routes was NOT TESTED. Those calls were not made.

Impact if the server only checks that some token is present: a customer could read or change another tenant's data, or operate admin functions. That impact is conditional. It is not a confirmed exploit.

Status: open, backend. The client no longer carries unused admin account path constants. Removing strings does not close the routes.

### Medium — no HSTS, stack header present

The sampled HTTPS response had no HSTS header and advertised `X-Powered-By: ASP.NET`. Port 80 redirects to HTTPS, which does not stop a first-request downgrade for a client that starts on HTTP. The app starts on HTTPS.

Status: observed. Open, backend or hosting.

### Medium — no server-side idempotency in the published contract

The client will not automatically repeat checkout. Two devices, or a client that never received the response, can still create two orders if the server commits both. NOT TESTED against the live checkout route.

Status: open, backend.

### Low — API URL is embedded

`ApiConstants.baseUrl` is a compile-time string. It will be recoverable from a release binary even with obfuscation. No attempt was made to hide it.

Status: accepted. Obfuscation is not a secrecy control.

## What was not done

- No credential stuffing, no IDOR probes, no malformed checkout, no payment call.
- No measurement of rate limits.
- No confirmation that the server recomputes prices.
