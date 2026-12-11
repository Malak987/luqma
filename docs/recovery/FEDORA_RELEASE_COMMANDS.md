# Fedora: import this branch, open a PR, and build a release

This file is a command list for a Fedora machine that already has the owner's GitHub login and Android signing key. It does not contain a token, a password, or a keystore. Do not paste those into chat, a commit, or this file.

The branch to recover is `security/production-readiness`. It must stay ahead of `main`. Do not merge the PR from these commands.

Nothing in this repository was built as a release APK or AAB. The machine that wrote this file had no Android SDK and no `android/key.properties`.

## 1. Import the bundle

Run this in an empty directory. `luqma-recovery/security-production-readiness.bundle` is the file attached with the handoff.

```bash
mkdir -p "$HOME/src"
cd "$HOME/src"
git clone --mirror security-production-readiness.bundle luqma.git
git -C luqma.git bundle verify security-production-readiness.bundle
git clone luqma.git luqma
cd luqma
git switch security/production-readiness
git log --oneline main..HEAD
git status --short
```

`git bundle verify` must print `The bundle records a complete history`. `git log main..HEAD` must list the security-audit commits, including the journey scenario. `git status --short` must be empty. If either check fails, stop. Do not push a partial history.

The bundle is a local copy. It does not authenticate to GitHub. Add the remote only after the checks pass:

```bash
git remote add origin https://github.com/Malak987/luqma.git
git fetch origin
git rev-parse HEAD
git rev-parse origin/main
```

`HEAD` must not equal `origin/main`. Do not reset, rebase, or force-push.

## 2. Push and open a PR without merging

Use an existing authorized login. On Fedora that is either `gh auth login` completed in a browser, or an SSH key already registered to the GitHub account. Do not put a personal access token in the shell history or in a command copied from chat.

```bash
git push -u origin security/production-readiness
gh pr create \
  --base main \
  --head security/production-readiness \
  --title "Production readiness review" \
  --body-file docs/PRODUCTION_READINESS.md
```

Stop there. Do not run `gh pr merge`. Do not enable auto-merge.

If `git push` asks for a username, cancel it. GitHub is not authenticated yet. Fix the login outside this file, then repeat only the push and `gh pr create`.

## 3. Check the toolchain before any release build

```bash
flutter --version
flutter doctor -v
test -n "$ANDROID_HOME" && test -d "$ANDROID_HOME"
sdkmanager --list | head
```

All four must succeed. `flutter doctor` must show a usable Android toolchain. If `ANDROID_HOME` is empty, install the SDK through Android Studio or the command-line tools and export it in the shell profile. Do not continue with a debug-signed file and call it a release.

Confirm the application id was not changed:

```bash
grep -n 'applicationId' android/app/build.gradle.kts
```

The expected value is `com.example.luqma_app`. Do not change it, and do not edit `google-services.json` or `firebase_options.dart`, without a separate approval. A store listing may later require a real application id. That is a product decision, not part of this recovery.

## 4. Configure production signing without writing secrets here

Create the upload key on the Fedora machine if one does not already exist. Store the keystore outside the repository, for example `$HOME/.luqma/upload-keystore.jks`. Back it up in the password manager or the team secret store. A lost upload key cannot be replaced casually.

```bash
mkdir -p "$HOME/.luqma"
chmod 700 "$HOME/.luqma"
keytool -genkeypair -v \
  -keystore "$HOME/.luqma/upload-keystore.jks" \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -alias upload
```

Skip `keytool` if the real upload key already exists. Never generate a second upload key for an app that Play already knows.

Create `android/key.properties` on that machine only. It is gitignored. Do not commit it.

```properties
storePassword=<from the secret store>
keyPassword=<from the secret store>
keyAlias=upload
storeFile=/home/<user>/.luqma/upload-keystore.jks
```

```bash
chmod 600 android/key.properties
git check-ignore -v android/key.properties
```

`git check-ignore` must name a gitignore rule. If it does not, stop before building.

## 5. Build the obfuscated release artifacts

R8 stays off. `android/app/build.gradle.kts` does not enable minify, and the written assessment says R8 is not safe until a device build is verified. Do not pass a Gradle flag that turns R8 on.

Flutter obfuscation is separate. Keep the symbol files. They are required to read a future crash report. They are not uploaded to Play.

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

Copy the symbol directory to the team secret store before deleting the build machine's copy. Do not commit it.

If the Gradle log says the release is using the debug signing config, stop. `android/key.properties` was not read. Do not install that APK as a production candidate and do not upload that AAB.

## 6. Install and inspect

```bash
adb devices
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

The device list must show one authorized device. Then check the installed package for a debuggable flag and for obvious secret strings. This is a packaging check, not a penetration test.

```bash
APK=build/app/outputs/flutter-apk/app-release.apk
$ANDROID_HOME/build-tools/*/aapt dump badging "$APK" | head -n 20
unzip -l "$APK" | grep -E 'key.properties|keystore|google-services.json' || true
strings "$APK" | grep -E 'AIza|BEGIN (RSA |OPENSSH )?PRIVATE KEY|aws_secret|password=' || true
```

`aapt dump badging` must not show `application-debuggable`. A match from `strings` needs a human look. Firebase client keys are expected in the app and are not server secrets. A private key, a keystore password, or `key.properties` inside the APK is a failure. Do not ship that file.

Use `docs/security/ANDROID_DEVICE_CHECKLIST.md` on the installed build. Do not mark a row passed from the Linux unit suite.

## What these commands do not prove

- They do not prove the backend is secure.
- They do not prove production can serve 1,000 requests per minute, 1,000 journeys per minute, or 1,000 concurrent customers. All three are untested on staging.
- They do not change the application id, Firebase files, UI, branding, animations, or API contracts.
