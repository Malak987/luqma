# Firebase Cloud Messaging for Luqma

Use the existing Firebase project `luqma-c3766`, sender `587240620921`.
The Runner identifies itself as `com.example.luqma_app` on Android and
`com.example.luqmaApp` on iOS. Keep those IDs when registering or selecting
the Firebase apps. The checked-in packages require the Flutter SDK compatible
with the existing lockfile and Android SDK 36 or later. Android minimum API is
24 with the selected Firebase SDK.

## Generate the native configuration

Run these commands from the app repository with a Firebase account that can
list and register apps in the existing Luqma project. Use macOS for iOS
signing and a real iOS device for APNs delivery verification.

```sh
npm install -g firebase-tools
firebase login --no-localhost
firebase apps:list --project luqma-c3766
dart pub global activate flutterfire_cli
dart pub global run flutterfire_cli:flutterfire configure --project=luqma-c3766 --platforms=android,ios --android-package-name=com.example.luqma_app --ios-bundle-id=com.example.luqmaApp
flutter pub get
flutter analyze
```

Verify that the Android config is `android/app/google-services.json` and
`ios/Runner/GoogleService-Info.plist` is included in the Runner target's Copy
Bundle Resources. The app initializes Firebase from these native client
configs. FlutterFire may also generate `lib/firebase_options.dart`. Only
Firebase client configuration belongs with the app. Service-account keys
and APNs private keys stay server-side.

Enable Push Notifications for the iOS App ID in the Apple Developer portal,
regenerate or refresh the provisioning profiles with the push entitlement,
and choose the correct development team in Xcode. Upload the APNs key in the
Luqma Firebase project's Cloud Messaging settings, with its Key ID and Team
ID. Match the aps-environment with the signing profile. Runner already
declares the Push Notifications entitlement and remote-notification
background mode.

## Backend coordination

Luqma sends the registration token in the authenticated
`PUT /api/Account/SaveFcmToken` request. Permission is requested after the first
authenticated foreground session. Android's default channel is
`luqma_customer_updates`. Foreground presentation uses that channel or its iOS
equivalent. Background and terminated notification messages are displayed by
the OS. The background Dart handler keeps data-only messages silent until a
payload and recipient contract is supplied.

Keep OS-rendered push contents generic across all app states. Old native
notifications already in transit cannot always be recalled. Provide an
authenticated way to unbind a device token on logout, an atomic single-owner
binding rule for a token, and a rule to remove tokens rejected by FCM. The
existing Logout operation has no documented FCM removal behavior. The client's
local rotation cancels visible notifications and delays new binding until any
previous installation token is deleted. This cleanup may have to wait for
connectivity.

Use the Android destination contract below for targeted taps. Keep visible
content generic until recipient handling and backend token reassignment are
verified end to end.

Verify on two test accounts that restoring a session, refreshing a token,
switching accounts while offline, and reopening from a push produce the
expected session ownership. Verify foreground, background and terminated
delivery on Android and iOS, including denied permission and APNs not yet
available.

### Android notification destination contract

The Android client now accepts the following FCM custom data. Confirm that
the backend sender emits this contract before relying on targeted navigation
in production. All data values are strings. Titles and bodies belong in
FCM's `notification` object.

| Key | Accepted value |
| --- | --- |
| `version` | `1` |
| `type` | `order_status`, `order_accepted`, `order_preparing`, `order_delivering`, `order_delivered`, `restaurant_offer`, `restaurant_new`, `product_offer`, or `general` |
| `recipientUserId` | UUID of the authenticated Luqma customer. Required for targeted navigation. The sender must derive it from the authorized recipient, not from the message text or a supplied route. |
| `orderId` | Order UUID. Required for the five order types. |
| `restaurantId` | Store UUID. Required for restaurant and product types. |
| `productId` | Menu item UUID belonging to the given store. Required for product offers. |

For manual tests, use a dedicated test account and deliver automatic messages
through the authorized test backend. Use an existing authorized test device
registration for Console tests. Keep test registration tokens out of logs,
reports and screenshots.

For a Firebase Console test, add these custom data pairs to a test notification
for a signed-in Android test device:

```text
version         1
type            order_status
recipientUserId <signed-in test customer UUID>
orderId         <UUID of an order owned by that customer>
```

For a restaurant offer, use `type=restaurant_offer`, replace `orderId` with
`restaurantId`, and keep the recipient. For a product offer, use
`type=product_offer` and add `productId` alongside `restaurantId`. Use
`type=general` with no destination IDs to open Home. The Firebase Console may
place these fields under **Additional options → Custom data**. Send generic
visible test content. Repeat with Luqma open, in the background, and after
dismissing it from Recents. The app should route only after the user taps.

Unsupported or incomplete data falls back to Home. A mismatched explicit
recipient is ignored. Order lookup uses the authenticated GetMyOrders pages
and falls back to My Orders if the order is missing. No order-by-ID endpoint
is present in the verified client contract. Store and product lookups use
the existing repositories, with products scoped to the selected store.
Unavailable catalog targets return to Home. The app ignores URLs and named
routes supplied by FCM.

### Legacy Android order notifications

The current automatic backend sender can send exactly `orderId`, `status`,
and `type` with no version or recipient. For this shape, the app accepts a
valid order UUID, a nonempty string type, and a known order status code
(`0`–`6`) or lifecycle name. This path opens orders only. An explicit version
always uses the versioned rules, and an invalid or mismatched explicit
recipient still causes rejection.

Before displaying a local foreground notification for a legacy order, Luqma
checks the exact order UUID in the authenticated customer's GetMyOrders
pages. It checks again on tap, verifies that the session is still current,
and uses the returned order details. The status in the push never updates
the order on its own. If an order is unavailable, the app uses the existing
safe fallback. Receiving a notification does not navigate.

Android can render notification text in the background or on a terminated
app before Flutter can check which customer is signed in. Preventing old
account content from being shown in those states still requires the server
to unbind old tokens. Client-side checks still protect in-app navigation.

## Android reliability and account ownership

On Android debug builds, the service emits fixed diagnostic categories for
missing Firebase resources, a project mismatch, initialization failure,
permission denial, token generation failure, backend sync failure, and local
presentation failure. It does not include exception text, credentials,
registration tokens, or notification payloads in diagnostic output.

The device stores the last server-acknowledged Android account/token pair in
secure storage. After session restoration, an exact match with the current
account and current FCM token can show foreground notifications during a
network failure while the app retries the existing token PUT. An initial or
rotated token must be acknowledged before the app trusts that binding. A
backend authentication rejection invalidates this locally trusted binding.
Logout and account switching clear it and rotate the Firebase token.

Once Luqma observes that an Android installation has switched accounts, it
suppresses foreground notification text under the existing account-history
guard, including after restart. A legacy order notice can be shown only
after the current customer’s order lookup verifies ownership. An accepted
push may still trigger a refresh of the authenticated customer's own orders.
These checks apply to banners shown by Flutter. For OS-rendered notifications,
use generic visible content until the backend can unbind old tokens.

The backend needs to associate each registration token with exactly one
account atomically. Repeated saves of the same token/account should be safe.
Logout needs an authenticated token unbind operation, or equivalent behavior
in the documented logout endpoint. Unbinding must affect only the caller's
binding and must not remove a binding already reassigned to another account.
Stop enqueueing pushes for removed bindings, discard tokens rejected by FCM,
and define a versioned recipient identifier for future client filtering.
Deletion and rotation on the device can be delayed offline and cannot retract
an OS push already in transit.

### Android device verification

1. On a configured debug build, sign into a test account and grant permission.
   Check the Luqma channel in Android Settings. Verify the first successful
   token sync on an authorized test backend without recording request bodies or
   credentials.
2. Use a generic Firebase Console test message to check foreground, background
   and cold-start presentation. For a cold start, dismiss Luqma from Recents
   instead of using Android Settings to force-stop it. Repeat with permission
   denied and then re-enabled from Settings.
3. With a previously acknowledged binding, restart the app signed in as the
   same account while the token-save API is temporarily failing on a test
   backend. Verify a foreground push still shows, an active order view refreshes,
   and sync recovers without duplicate saves for the same successful binding.
4. Sign out while offline, sign into a second test account, and restore network
   access. Verify the old binding is never used to show Android foreground
   content, the old token is deleted before the next binding is saved, and
   unverified foreground text stays hidden after account switching. Check OS
   delivery and server-side unbinding separately.

### Release build checks

The shared Android manifest includes the exact `FLUTTER_NOTIFICATION_CLICK`
filter with the `DEFAULT` category on `MainActivity`. Android uses
`luqma_customer_updates` as the default notification channel and requests
notification permission on supported versions. Automatic token setup remains
disabled until the app has an authenticated session and permission.

Build and inspect the release artifact with the approved Android Firebase
client configuration. The repository does not ship
`android/app/google-services.json`. The checked-in Gradle release build
currently uses the debug signing configuration, so supply the approved
production signing setup before distributing an APK or app bundle.

```bash
flutter build apk --release
find build/app/intermediates -path '*/merged_manifest*/release/*' -name AndroidManifest.xml
```

After installing the correctly signed build, check the installed intent
resolution and repeat the device checklist in all three app states:

```bash
adb shell cmd package resolve-activity --brief \
  -a FLUTTER_NOTIFICATION_CLICK \
  -c android.intent.category.DEFAULT \
  -p com.example.luqma_app
```

The expected component is `com.example.luqma_app/.MainActivity`. The
`tool/check_android_notification_activity.sh` smoke test also checks cold
and warm activity launches through this action. It does not exercise FCM
delivery or authorization.
