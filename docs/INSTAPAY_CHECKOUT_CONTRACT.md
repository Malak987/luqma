# Luqma: direct InstaPay checkout

## Store response

The supplied `GET /api/Store/GetAll` response includes `isPickup`, `isDineIn`,
`isDelivery` and nullable `instaPayNumber`, `instaPayName`, and
`instaPayPaymentLink`. The client reads the same fields on
`GET /api/Store/GetById/{id}`. The deployed detail endpoint must publish the
store's current payment fields too: checkout uses that response for the payee,
never an old listing or the contact `phoneNumber`. The live detail response
was not verified.

A fulfillment flag of `false` greys out that method in checkout and blocks
submission after a fresh store availability check. If all three flags are
`false`, new cart additions and checkout submission are disabled; browsing and
removing existing cart items still work. Until `GET /api/Store/GetById/{id}`
publishes the same flags, missing detail fields can use the last public listing
values for that store in the current app process. Explicit detail flags win.
If neither endpoint provides a flag, the old client behavior is retained. The
backend must enforce open/active status and enabled methods atomically on
checkout; hiding a button does not enforce an order policy on the server.

## Choosing a payment method

Cash is the default option. The user can copy a valid InstaPay mobile number
and transfer manually without an external link. For an IPA-only destination,
configure an official link; otherwise the customer needs the recipient already
saved as a favorite to send by IPA. `instaPayName` can hold an optional display
name. If it contains an InstaPay IPA, that address must match the link.
If a link is supplied, the client accepts the HTTPS
`ipn.eg/S/<handle>/instapay/<token>` format only, without credentials, a query,
or a fragment. An explicit IPA must agree with the link's recipient. A
malformed link is not used, and the app never generates a link from a number.
An explicit `instaPayCheckoutEnabled: false` still disables the choice. When
the flag is absent, valid payment details are sufficient to display it.

## Required order contract before transferring

Store data alone does not confirm that a transfer is due. The checkout wire
contract below still requires verification with the deployed order API. The
server must verify that the configured recipient belongs to the store.

1. Accept the optional string `paymentMethod: "instaPay"` on the existing
   authenticated `POST /api/Order/Checkout`. An example pickup request is
   `{"orderType":0,"paymentMethod":"instaPay"}` using the existing pickup
   code. For cash, the request remains unchanged and omits `paymentMethod`.
   Use the authenticated user's cart to determine the store, the approved
   recipient and the final total including tax, discounts and delivery. Do not
   accept an amount, payment link or paid status from the client. Reject
   unsupported methods/destinations instead of falling back to cash. Do not
   fulfill a pending order as if payment were confirmed.

2. Return the same order shape from checkout and `GET /api/Order/GetMyOrders`,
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
       "recipient": "01200000001",
       "recipientName": "اسم مستلم تجريبي",
       "link": null
     }
   }
   ```

   Create InstaPay orders with fulfillment status `0` (new) and payment status
   `pending`. `amountMinor` is a positive integer in piastres; it must equal
   the order's exact EGP `totalAmount`. Keep the store, recipient, amount and
   optional link bound to this order, not to a later restaurant setting. The
   client checks the approved recipient before showing transfer instructions.
   If that confirmation is missing or inconsistent, the customer is told not
   to transfer and to check order history. After verifying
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
For manual transfers the confirmed recipient can be copied, but there is no
open-link button.

## Opening InstaPay and returning to Luqma

After the customer confirms, the app creates a pending order through checkout.
Only a valid pending payment on the returned new order can open the bank link
automatically. Luqma tries to copy the exact server total in EGP, then opens
the unchanged official link once on entry from checkout. It prefers the
installed app and falls back to an external browser when needed. The order
details retain the exact amount and a manual open action. A
payee without a link uses the manual transfer instructions. Reopening a
receipt from order history never launches the bank app automatically.

On return, Luqma refreshes the open order using GetMyOrders. A return or
launch leaves the payment pending unless the server returns a new payment
status. A payment action is available only while the order is new and its
payment is pending. InstaPay controls its own recipient notifications. The
Luqma dashboard verifies the transfer against the restaurant's received funds.

The dashboard should display fulfillment and payment statuses independently,
show the expected amount and recipient for each order, and require current
store ownership and payment verification before confirmation. A merchant
confirms receipt only after matching the actual transfer and recording a
unique transfer reference. Verification and order confirmation must be checked
on the server, with repeated actions handled idempotently. Show the same
instaPayPayment object in GetMyOrders so the customer sees the result.

## Testing and rollout

Use the supplied development link **only in local tests**. The Dart tests use
fake HTTP and fake link launching. Do not open a real transfer to test checkout.
Test stores should include different recipients, one with no link, and one
disabled per fulfillment method. Test interrupted checkout by using the
existing order-history recovery path; do not send a second checkout request
for an ambiguous response. Verify the order stays pending after leaving and
returning, until the backend publishes a merchant-verified result.
