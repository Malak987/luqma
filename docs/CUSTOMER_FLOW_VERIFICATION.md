# Customer flow verification

## Store availability and tables

The cart and checkout use the current server-reported store availability.
The published opening and closing times are display data. They have no time zone,
weekly schedule, holiday exceptions, or explicit overnight semantics. The client
uses the fresh `isOpenNow` and `isActive` fields for all order methods and rejects
unknown availability. The backend must compute those fields using the store's
time zone and enforce data ownership and store availability atomically in
Checkout. A store can still close between a successful lookup and the Checkout
POST.

Cart increases check availability. Checkout verifies cart membership in the
selected store and checks availability again just before submitting. The cart
response does not identify its store. A restored cart may require the customer
to reopen the restaurant before checkout if the store is unknown. Removals stay
available even when the store cannot be verified.

The existing tables endpoint provides a table ID, store ID, name, and capacity.
The picker groups unique tables returned for that store by capacity and preserves
a selection only while it remains valid. Live table occupancy, reservability,
and separate table categories require a backend contract.

## Session and verification

The client invalidates authenticated Dio requests and clears private session
state on logout. Existing notification cleanup rotates the local FCM token and
clears pending destinations and local notifications. Server revocation and FCM
unbinding require a documented authenticated contract. The project only has a
logout path constant and no supported refresh-token, revocation, or step-up
reauthentication flow. Server-owned account deletion and retention behavior
must follow the API policy. Failed deletion keeps a valid session.

Password recovery and email verification share a local, encrypted resend ledger.
It stores normalized account identifiers, operation names, counts, and deadlines.
The wait after the first through fifth send is 60 seconds, 2 minutes, 10 minutes,
1 hour, and 6 hours, respectively. The existing maximum resend count remains.
An attempt is reserved before transmission, including ambiguous connection
failures. An HTTP 429 wait extends the local deadline. Successful recovery or
email verification clears that flow. Registration already sends the initial
email. The existing-code links let customers enter a code after a restart
without consuming another resend. There is no customer phone verification flow in the repository.

This client ledger persists across navigation and normal restarts. A reinstall,
a clock moved forward between launches, or use of another device can bypass
local limits. The backend must enforce limits, publish a trustworthy Retry-After,
and keep request responses and timing consistent for existing and unknown
accounts.

## Before distribution

- Run the Flutter analyzer and the full test suite with the supported SDK
  and committed lockfile before changing dependency versions.
- Verify Arabic and English on narrow phones, landscape, and tablets with
  small and large system fonts. Include the keyboard during address and account
  input. Check a closed store, a store that closes during checkout, a mixed
  cart, and removal from a closed store.
- Use approved Android client Firebase configuration and release signing.
  Follow the [Android notification release checks](FIREBASE_MESSAGING_SETUP.md#release-build-checks).
- Verify Checkout's production order type build defines with the backend
  contract and run a signed Android release build before publishing.
