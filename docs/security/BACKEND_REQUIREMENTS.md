# Backend requirements before launch

The Flutter client cannot close these. None of the authorization or price checks below were executed against production. Do them on staging with isolated accounts.

## Authorization

Every route must enforce the caller's role. A valid customer JWT must not be enough.

Reject customer tokens for at least:

- `POST /api/Account/ArchiveUser/{id}`
- `POST /api/Account/UnarchiveUser/{id}`
- `GET /api/Account/GetAllUsers`
- `GET /api/Account/GetUserById/{id}`
- `GET /api/Order/GetAll`
- `PUT /api/Order/UpdateStatus/{id}`
- commission mutation routes
- driver create, update, and activate routes
- catalog create, update, delete, upload, and set-active routes
- advertisement create, update, delete, approve, and upload routes

Customer routes must still scope data to the authenticated user:

- order reads
- address reads and writes
- cart and favorites
- `PUT /api/Account/SaveFcmToken` must store the token for the authenticated user only
- `DELETE /api/Account/DeleteAccount` must delete only the caller

Return `userId` on order payloads. The client compares it when present. If it is missing, the client still shows an order that came back from `GetMyOrders`, because that list is supposed to already be scoped.

Disable Swagger, or require an admin credential, on the production host. It answered 200 without a token on 2026-12-10.

## Checkout integrity

`POST /api/Order/Checkout` must, in one transaction:

- Load the caller's server-side cart. Ignore any client price, quantity, fee, discount, or total, including extra JSON fields the schema does not list.
- Reject missing, inactive, or wrong-restaurant products and add-ons.
- Reject quantity below 1 on add and outside 0-99 on update. Reject negative numbers.
- Recompute option prices, add-on prices, discounts, tax, and delivery fee from current server data.
- Reject an offer that is expired, inactive, over its limit, or owned by another restaurant.
- Reject a restaurant that is closed, inactive, or does not offer the requested `orderType`.
- Reject an address that is not owned by the caller, or that is outside the delivery area.
- Reject a table that is not active at that restaurant.
- Use payment method `0` as cash and `1` as InstaPay. Do not accept a string alias that changes the meaning.
- For method `1`, create the order as unpaid. Do not fulfill it until a separate reconciliation path confirms the transfer. The client does not send payment proof.
- Return the server total. The client displays that total.

## Idempotency

The published `CreateOrderRequest` has no idempotency field. Add one, or derive idempotency on the server. Until that exists, a timeout after the server has committed can create a second order from another device. The current app does not automatically retry the same checkout POST, and the checkout screen blocks a second tap. That is not a server guarantee.

## Session and abuse controls

- Short-lived access tokens, revocation on logout and account deletion, and a refresh design if silent renewal is required. The client logs out when `expiresAt` is missing or in the past, and on an authenticated 401.
- Rate-limit login, registration, OTP resend, and password reset. The client may retry a slow login up to two extra times.
- Validate FCM token ownership before sending an order notification.
- Add HSTS. The sampled response had none. Remove `X-Powered-By`.
- Add a health endpoint that does not expose secrets. `/health` returned 404.
- Enforce a maximum page size. The client asks for 10 orders per page.

## Data and scale

These could not be verified. There is no backend project in this repository.

- Index the columns used by store, menu, cart, and order lists.
- Avoid N+1 loads on menu and order detail.
- Use a transaction isolation level that prevents two checkouts from reading the same cart twice.
- Pool database connections and set a hard ceiling.
- Put rate limiting and a WAF in front of the host. Shared hosting is a single noisy neighbor and a shared certificate.
- Do not pin, and do not stay on, a wildcard `*.runasp.net` certificate if a private host name is a launch requirement. Move to a dedicated name first.
- Queue notification and image work. Do not send SMS or push from the request thread during a spike.
- Back up the database and test a restore. That test is NOT TESTED here.
- Keep payment secrets, database passwords, and the Google Routes key on the server. `tool/store_routes_service.py` already expects `GOOGLE_ROUTES_API_KEY` in the environment. Do not move that key into the app.

## What the client will not do

- Hide the API URL.
- Decide that an InstaPay order is paid.
- Block rooted devices.
- Call Play Integrity or App Attest without a server verifier.
- Upgrade `flutter_secure_storage` to 11 in this change. Do that only with an on-device migration test.
