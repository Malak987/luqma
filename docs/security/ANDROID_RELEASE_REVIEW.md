# Android release configuration

Date: 2026-12-10. Branch: `security/production-readiness`.

## Build status

No release APK was built. No release AAB was built.

Both conditions in the release request were missing:

- Toolchain: `flutter doctor` reported `Unable to locate Android SDK`. `ANDROID_HOME` was unset. No `sdkmanager` or `android.jar` was present. An obfuscated Android build cannot be produced here.
- Authorized signing: `android/key.properties` does not exist. No upload keystore was provided. `tool/build_release_appbundle.sh` refuses to run without `key.properties`. A debug-signed bundle was not created, because it would not be a store artifact and would not be an authorized signing configuration.

No keystore was generated. No signing secret was invented. The generated-artifact inspection below was therefore not possible. What follows is a source review of the release configuration, not an inspection of a binary.

## What the release configuration does today

`android/app/build.gradle.kts`

- If `android/key.properties` exists, release signing uses it. The file is gitignored, along with `*.jks` and `*.keystore`.
- If it does not exist, release still falls back to the debug signing config so a local `flutter run --release` can start. That fallback is not acceptable for Play upload.
- `isMinifyEnabled` is not set. R8 is off.
- `isShrinkResources` is not set.
- `applicationId` remains `com.example.luqma_app`. It matches the committed Firebase client config. It was not changed, because changing it without a new Firebase app and a store decision would break the already tested Android install and notifications.

`tool/build_release_appbundle.sh` is the store command:

```bash
flutter build appbundle --release --obfuscate --split-debug-info=build/symbols/android
```

It was not executed. `build/symbols/` is gitignored. No symbols were generated. There is no APK script. An obfuscated APK would be a separate `flutter build apk --release --obfuscate --split-debug-info=...` after the SDK and the keystore exist. It was not run.

## Can R8 be enabled safely now?

No. Do not enable it in this branch.

R8 is a shrinker and obfuscator for Java and Kotlin bytecode. It is separate from Dart `--obfuscate`. Turning it on without a release install on a device can remove classes that Firebase Messaging, flutter_local_notifications, MapLibre, geolocator, url_launcher, JNI, and flutter_secure_storage look up by reflection or by generated registrants.

`android/app/proguard-rules.pro` keeps Flutter, Firebase, Play services, and the secure-storage package. It does not mention MapLibre, geolocator, or the notification icon resources. Those rules have not been verified against a minified build. The file is not referenced by Gradle, so enabling minify without also setting `proguardFiles` would ignore them.

The Android app was already manually tested with R8 off. Enabling it here would change that tested binary without a device to confirm notifications, maps, auth, cart, checkout, or InstaPay still open. That is not a safe change.

When a device and a release keystore exist, the safe sequence is:

1. Build an obfuscated, R8-off app bundle and install it. Confirm notifications, a notification tap, maps, login, cart, cash checkout, and the InstaPay screen.
2. Only then set `isMinifyEnabled = true` and `isShrinkResources = true` for the release build type, point `proguardFiles` at `proguard-rules.pro`, and repeat the same device checks.
3. If a plugin class is missing, add a keep rule for that plugin and repeat. Do not ship the first minified build that has not been installed.

Until that sequence has been done, R8 stays off. This review does not claim a minified build works.

## Secrets and debug information in source

No release binary was available to unzip. The source review found:

- `android/key.properties` is absent and gitignored.
- No `.jks` or `.keystore` is in the tree.
- Firebase client files remain in the app project. They contain client API keys, not a private service-account key. Those values are not copied here. They are still recoverable from a release binary. Restrict them in Google Cloud by package name and signing certificate. Restriction status is NOT TESTED.
- `ApiConstants.baseUrl` is a compile-time string. Obfuscation does not hide it. No attempt was made to hide it.
- Release and profile builds replace `debugPrint` with a no-op. That is not a substitute for inspecting logcat on a device. Device logcat was NOT TESTED.
- `build/symbols/` is the place for Dart debug symbols. It must stay out of the public repository. Nothing was generated to inspect.

## Behavior that was left in place

- Impeller remains disabled on Android. The existing manifest comment says that is for frame recovery after backgrounding. It was not flipped.
- `MainActivity` stays exported because it is the launcher. `taskAffinity` stays empty.
- The `FLUTTER_NOTIFICATION_CLICK` intent filter stays, so notification taps are unchanged.
- There is still no custom URL scheme. In-app routes were not edited.
- Cleartext remains disabled. Network security config trusts system CAs only and does not pin the shared wildcard.
- Backup and device-transfer rules still exclude the Flutter secure-storage and shared-preferences files. A restore test was NOT TESTED.

Firebase notifications, maps, authentication, cart, checkout, and InstaPay were not rebuilt and not reinstalled. Their source paths were not removed or redirected.
