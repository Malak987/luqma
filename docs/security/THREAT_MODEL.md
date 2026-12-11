# Luqma threat model

Date of review: 2026-12-10. Scope: the Flutter customer application in this repository, plus observations of the public API origin already configured in the client. Backend source and staging infrastructure were not in the repository.

This is a design and code review. It is not a penetration test. Items marked NOT TESTED were not exercised against a live system.

## Assets

- Customer session token, user id, and profile.
- Delivery addresses, including coordinates and free-text details.
- Cart contents and order history.
- FCM device token binding.
- InstaPay recipient details returned by the store API. These are payment destinations, not proof of payment.
- Order integrity: price, quantity, discount, delivery fee, and payment state.
- Restaurant and menu data. This is public catalog data, not a customer secret.

## Actors

- Customer, using the official app.
- Another customer, or anyone who can call the API.
- A person with temporary access to an unlocked device, a backup, or a rooted device.
- A network attacker on the path between the phone and the API.
- The shared-hosting operator for `*.runasp.net`, and anyone who can obtain a certificate for that wildcard.
- A reverse engineer of the Android or iOS binary.

## Trust boundaries

The phone is an untrusted client. Obfuscation, root checks, and certificate pinning are not the security boundary. The API must authorize every sensitive action and recompute every price.

The configured origin is `https://luqma-api.runasp.net`. The URL is present in the client and cannot be hidden. Hiding it is not a goal of this review.

## What the client already enforces

- Session material is written through `flutter_secure_storage`, not `SharedPreferences`.
- Public catalog requests do not receive the bearer token. The shared Dio client strips `Authorization` unless the call opts in.
- Logout and a rejected session cancel in-flight authenticated calls and clear stored credentials.
- Checkout sends only `orderType`, `paymentMethod`, and the applicable `addressId`, `tableId`, `offerCode`, and `notes`. It does not send a price, quantity, discount, or paid flag.
- Payment method values remain `0` for cash and `1` for InstaPay.
- Checkout retries are disabled. A lost response opens order history instead of posting again.
- The checkout cubit ignores further taps while a submission is in flight and after a receipt or an uncertain failure.
- InstaPay details are accepted only for an official `https://ipn.eg/...` link or a validated recipient. Selecting InstaPay does not set a paid state in the client.
- Notification routes ignore raw URLs in the payload and resolve orders through the signed-in customer's order list.
- Favorite removal and membership paths now encode the menu-item id.

## Abuse cases

| Case | Client control | Server control required | Live result |
| --- | --- | --- | --- |
| Price, fee, or discount tampering | Body allowlist; no price fields | Recompute from the cart and current catalog inside the checkout transaction | NOT TESTED |
| Negative or excessive quantity | Rejected before Add; Update rejects below 0 and the use case rejects above 99 | Enforce 0-99 atomically | NOT TESTED |
| Expired or foreign offer | Client re-reads the offer before submit | Reject unknown, expired, or wrong-store offers | NOT TESTED |
| Another customer's order, address, or notification | Client compares `userId` when present | Scope every read and write to the authenticated user | NOT TESTED |
| Duplicate checkout | Single-flight UI; no automatic POST retry | Idempotency key honored by the server | NOT TESTED |
| InstaPay marked paid by the client | No paid field is sent or inferred | Payment confirmation only after reconciliation | NOT TESTED |
| Stolen token replay | Token is stored in secure storage; no refresh protocol in the client | Short lifetime, revocation, and audience checks | NOT TESTED |
| Cleartext or redirect to another host | HTTPS required; production client does not follow redirects | HSTS on the API | App-side implemented; API HSTS absent on the sampled response |
| Backup of the address snapshot | Android backup disabled and known preference files excluded | Not a server issue | Device restore NOT TESTED |
| Admin route called with a customer token | Unused admin path constants removed from the client | Role checks on every admin route | NOT TESTED |

## Out of scope for a client fix

- Database indexes, connection pools, and horizontal scaling.
- Payment-provider confirmation.
- SMS and notification fan-out.
- Play Integrity and App Attest verdicts. Both need a server verifier. They were not added, because a client-only check would either be bypassed or could block legitimate customers.
- Root and jailbreak detection as a blocker. It is a weak signal and would reject some real devices. It was not added.

## Residual risk accepted for this change set

The address snapshot remains in `SharedPreferences` so Home can open from a synchronous cache. Android backup of that file is now excluded, and `allowBackup` is false. A rooted device can still read it. Moving the cache into secure storage would make the first read asynchronous and was not done, to preserve the existing warm start.
