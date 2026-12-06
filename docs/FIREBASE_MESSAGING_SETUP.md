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

Provide the payload fields for destination routing and an authoritative
recipient identifier before enabling sensitive content or deep links.
Register a `NotificationTapRouter` resolver to map the agreed payload to
existing Luqma routes. Taps currently keep the customer in the normal
application flow.

Verify on two test accounts that restoring a session, refreshing a token,
switching accounts while offline, and reopening from a push produce the
expected session ownership. Verify foreground, background and terminated
delivery on Android and iOS, including denied permission and APNs not yet
available.

### Opening the destination on tap

The backend and Flutter need to agree on a small, versioned `data` payload.
For an order notification, the required information is the destination type,
the order ID, and the recipient account ID. For a product notification, the
required information is the destination type, the store ID, the menu item ID,
and the recipient account ID. FCM data values are strings. Keep customer-facing
copy in the FCM `notification` object and use the authenticated API to load
details after launch.

Ask the backend team for one redacted example emitted by the current sender
for each destination. If the sender does not include these fields yet, agree
on their names before implementing the app resolver. The resolver must verify
the recipient against the current session and use only supported destinations.

Foreground notification delivery now also signals the visible Orders screen
to refresh via the authenticated Orders API. The API response stays the source
of order status.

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

The current notification contract has no verifiable recipient field. Once the
app observes that an Android installation has switched accounts, it suppresses
foreground notification text on that installation, including after restart.
An accepted push may still trigger a refresh of the authenticated customer's
own orders. This safeguard applies to Dart-rendered banners. Android renders
OS notification messages in the background, so the backend must keep their
content generic until recipient handling is agreed and verified.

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
