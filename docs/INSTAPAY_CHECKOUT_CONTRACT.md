# Luqma: direct InstaPay checkout

## Confirmed store response

The supplied `GET /api/Store/GetAll` response includes `isPickup`, `isDineIn`,
`isDelivery` and a separate nullable `instaPayNumber`. All ten supplied stores
have a null InstaPay number, and none publishes a payment link. `phoneNumber`
is contact information, never a payout destination. An InstaPay number or IPA
alone is not a payment link.

A fulfillment flag of `false` disables that method in checkout and blocks
submission after a fresh store availability check. Until `GET /api/Store/GetById/{id}`
publishes the same flags, missing detail fields can use the last public listing
values for that store in the current app process. Explicit detail flags win.
If neither endpoint provides a flag, the old client behavior is retained. The
backend must enforce open/active status and enabled methods atomically on
checkout; hiding a button does not enforce an order policy on the server.

## Required server contract to enable InstaPay

The following fields are **proposed additions**, not verified deployed fields.
There is no new URL in the app. Cash remains the only payment choice until the
existing API explicitly supports this contract and the store has a valid link.

1. Add these fields to `data.items[]` of `GET /api/Store/GetAll` and `data` of
   `GET /api/Store/GetById/{id}`:

   ```json
   {
     "isPickup": true,
     "isDineIn": false,
     "isDelivery": true,
     "instaPayNumber": "example_diner@instapay",
     "instaPayCheckoutEnabled": true,
     "instaPayPaymentLink": "https://ipn.eg/S/example_diner/instapay/ExampleToken"
   }
   ```

   `instaPayCheckoutEnabled` is a JSON boolean, default `false`. Publish `true`
   only when the store and order API can accept pending InstaPay checkout. The
   backend must verify that the recipient belongs to the store; the Flutter app
   cannot verify the bank account behind a link. The app accepts the supplied
   HTTPS `ipn.eg/S/<handle>/instapay/<token>` link format only, without credentials,
   a query string or a fragment. When `instaPayNumber` is an IPA (contains `@`),
   it must agree with the link's recipient. No phone or IPA is converted to a link.

2. Accept the optional string `paymentMethod: "instaPay"` on the existing
   authenticated `POST /api/Order/Checkout`. An example pickup request is
   `{"orderType":0,"paymentMethod":"instaPay"}` using the existing pickup
   code. For cash, the request remains unchanged and omits `paymentMethod`.
   Use the authenticated user's cart to determine the store, the approved
   recipient and the final total including tax, discounts and delivery. Do not
   accept an amount, payment link or paid status from the client. Reject
   unsupported methods/destinations instead of falling back to cash. Do not
   fulfill a pending order as if payment were confirmed.

3. Return the same order shape from checkout and `GET /api/Order/GetMyOrders`,
   with an optional `instaPayPayment` object. Example `data` of a checkout
   response (existing receipt fields still apply):

   ```json
   {
     "id": "<order-id>",
     "userId": "<authenticated-customer-id>",
     "storeId": "<store-id>",
     "storeNameAr": "مطعم المثال",
     "storeNameEn": "Example Diner",
     "orderType": 0,
     "status": 0,
     "totalAmount": 125.50,
     "items": [],
     "instaPayPayment": {
       "storeId": "<same-store-id>",
       "status": "pending",
       "currency": "EGP",
       "amountMinor": 12550,
       "recipient": "example_diner@instapay",
       "link": "https://ipn.eg/S/example_diner/instapay/ExampleToken"
     }
   }
   ```

   Create InstaPay orders with fulfillment status `0` (new) and payment status
   `pending`. `amountMinor` is a positive integer in piastres; it must equal
   the order's exact EGP `totalAmount`. Keep the store, recipient, amount and
   link bound to this order, not to a later restaurant setting. After verifying
   funds, the authorized restaurant can change only the payment status to
   `verified` or `rejected`. Cash orders omit this object or send `null`.
   Opening the link, returning to Luqma, copying the amount, and submitting a
   receipt are not payment confirmation. Do not approve fulfillment based on
   any of those actions.

No customer reference or receipt-upload endpoint was confirmed, so the client
does not collect or send them. If added, require authenticated order ownership,
accept only a transaction reference and/or receipt attachment, and keep payment
pending until merchant verification. Never collect an InstaPay PIN, password,
or OTP. The provider's official support for URL-based amount prefill was not
verified. The app opens the published link unchanged and offers a separate copy
button on the server-confirmed payment total rather than guessing `?amount=`.

## Testing and rollout

Use the supplied development link **only in local tests**. The Dart tests use
fake HTTP and fake link launching. Do not open a real transfer to test checkout.
Test stores should include different recipients, one with no link, and one
disabled per fulfillment method. Test interrupted checkout by using the
existing order-history recovery path; do not send a second checkout request
for an ambiguous response. Verify the order stays pending after leaving and
returning, until the backend publishes a merchant-verified result.
