# Local setup on Fedora

This archive is the complete Flutter source based on `3ccd21485a68176069b01a2b5aa94bbd2ada7350` on `security/final-hardening`, with the changes described in [the final readiness report](docs/FINAL_PRODUCTION_READINESS.md). It contains no Git history, generated build output, or release signing materials.

Do not change the application id, Firebase files, API contracts, branding, UI, checkout field names, or payment codes while setting this up.

## 1. Fedora packages

Install these if they are not already present:

```bash
sudo dnf install -y git unzip zip curl wget java-17-openjdk-devel which
```

You also need:

- Flutter SDK `>=3.27.0`. The audit ran on Flutter 3.50.2 and Dart 3.14.2. The final checks used Flutter 3.44.0 and Dart 3.12.0 in a disposable copy. With that SDK, run ordinary `flutter pub get` in the extracted project. The imported lockfile requires a five-package SDK resolution change on 3.44.0. See the final report before committing any lockfile change. `pubspec.yaml` allows Dart `>=3.6.0 <4.0.0`.
- Android SDK with platform tools, build-tools, and a platform that matches `android/app/build.gradle.kts`. `flutter doctor -v` is the check that matters.
- A physical Android device with USB debugging, or continue with Codex until the device is connected. This archive was not built into an APK or AAB.
- k6, only when you run the load scripts. The local script check used k6 0.57.0. In that version, `__ENV` is filled by `k6 run -e`, not by the shell environment.

Do not install a release keystore inside the extracted project. Keep it outside the tree.

## 2. Extract and install dependencies

```bash
unzip -t Luqma_Final_Optimized_Source.zip
unzip Luqma_Final_Optimized_Source.zip -d "$HOME/src"
cd "$HOME/src/Luqma_Final_Optimized_Source"
flutter --version
flutter pub get
```

`flutter pub get` recreates `.dart_tool/` and `android/local.properties`. Those were excluded on purpose. The committed example is `android/local.properties.example`. If you add a Maps key, put it only in the untracked `android/local.properties` and restrict it to package `com.example.luqma_app` plus your debug and release SHA-1. Do not commit that file.

Confirm the application id before the first build:

```bash
grep -n 'applicationId' android/app/build.gradle.kts
```

The expected value is `com.example.luqma_app`. Do not edit `android/app/google-services.json`, `ios/Runner/GoogleService-Info.plist`, or `lib/firebase_options.dart`.

## 3. Run the application

Debug run, after `flutter doctor -v` shows a usable Android toolchain and `adb devices` shows one authorized device:

```bash
flutter run
```

Automated tests, when you want to repeat the Linux suite locally:

```bash
flutter analyze
flutter test
```

The audit result on the build machine was 1,450 passed, 0 failed, after commit `98ccd18`. Analyzer result was 425 info, 0 errors, 0 warnings. Those counts are not a device result. Older files in `docs/` still say 1,435 tests and 426 info findings. That was the earlier baseline, before the last commit. Do not treat either number as production capacity.

## 4. Release APK and AAB

R8 stays off. `android/app/build.gradle.kts` does not enable minify. Do not pass a Gradle flag that turns R8 on. Dart obfuscation is separate and is what the commands below enable.

Create the upload key outside the repository if one does not already exist. Skip this if Play already has an upload key. Never generate a second upload key for an app Play already knows.

```bash
mkdir -p "$HOME/.luqma"
chmod 700 "$HOME/.luqma"
keytool -genkeypair -v \
  -keystore "$HOME/.luqma/upload-keystore.jks" \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -alias upload
```

Create `android/key.properties` on this machine only. It is gitignored. Do not commit it. `storeFile` in the example is resolved from `android/app/`, so an absolute path is safer:

```properties
storePassword=<from your secret store>
keyPassword=<from your secret store>
keyAlias=upload
storeFile=/home/<you>/.luqma/upload-keystore.jks
```

```bash
chmod 600 android/key.properties
git check-ignore -v android/key.properties
```

If this extracted tree has no `.git` directory, `git check-ignore` will not work. In that case, confirm the filename is exactly `android/key.properties` and that you did not copy the keystore into the project.

Build both artifacts. Keep the symbol files. They are required to read a future crash report. They are not uploaded to Play.

```bash
mkdir -p "$HOME/.luqma/symbols"
chmod 700 "$HOME/.luqma/symbols"
flutter build apk --release --obfuscate \
  --split-debug-info="$HOME/.luqma/symbols/$(date +%Y%m%d)"
flutter build appbundle --release --obfuscate \
  --split-debug-info="$HOME/.luqma/symbols/$(date +%Y%m%d)"
```

Expected outputs:

- `build/app/outputs/flutter-apk/app-release.apk`
- `build/app/outputs/bundle/release/app-release.aab`

`tool/build_release_appbundle.sh` builds only the app bundle, and only if `android/key.properties` exists. Use the `flutter build apk` command above for the APK. If Gradle says the release used the debug signing config, stop. Do not install that APK as a production candidate and do not upload that AAB.

More command detail is in `docs/recovery/FEDORA_RELEASE_COMMANDS.md`.

## 5. Physical device tests still open

Install the signed release APK, then follow `docs/security/ANDROID_DEVICE_CHECKLIST.md`. Mark a row only after the action on the device. The Linux suite does not pass any row.

Also check these two client changes on the device. Unit tests passed, but the device behavior was not observed:

- A restaurant or order phone button opens the dialer with only the displayed number. Android package visibility for `tel` was added in the manifest. Confirm a dialer is offered.
- Log out, then confirm another account does not see the previous account's cached images, cart, or address.

Do not claim FPS, battery, memory, or startup time unless you measure them on this device.

## 6. Security and performance tests still open

Do not run k6, scanners, or active security tests against `luqma-api.runasp.net` or any `*.runasp.net` host. The scripts refuse those names. There is no override.

Local script check, not a capacity result:

```bash
python3 tests/load/k6/mock_server.py 18080
k6 run -e LUQMA_MOCK_URL=http://127.0.0.1:18080 tests/load/k6/validate_journey_workload.js
```

Stop the mock when the check finishes. A passing local check does not mean scenario H passed.

Staging load is specified in `docs/performance/STAGING_LOAD_TEST_CHECKLIST.md`. Scenarios A–H are all NOT TESTED on staging. Keep these three figures separate:

- Scenario C: 1,000 single API actions per minute.
- Scenario H: 1,000 newly started full journeys per minute.
- Scenario D: 1,000 concurrent virtual users.

None of those was measured. Do not report a local mock run as any of them.

## 7. Staging and backend requirements

Backend source is not in this archive. `docs/security/BACKEND_REQUIREMENTS.md` is the launch list. The client cannot close it.

Before any staging k6 run, you need a hostname you control, synthetic accounts and catalog data, host metrics, and the environment variables in the staging checklist. Checkout in those scripts stays cash method `0` and stays a dry run unless `LUQMA_CHECKOUT_MODE=staging-post` and `LUQMA_AUTHORIZE_CHECKOUT=yes` are both set. Do not put tokens or passwords in git or in a chat log.

Payment mapping in the app remains `"0"` cash and `"1"` InstaPay. The client does not mark InstaPay paid from the selection. Whether the server created one order, recomputed the price, or kept InstaPay unpaid is BACKEND REQUIRED and NOT TESTED.

## What this setup does not prove

- It does not prove the backend is secure.
- It does not prove production can serve 1,000 actions per minute, 1,000 journeys per minute, or 1,000 concurrent customers.
- It does not change the application id, Firebase files, UI, branding, animations, or API contracts.
