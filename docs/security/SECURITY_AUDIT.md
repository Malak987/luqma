# Luqma security audit

Review date: 2026-12-10. Branch: `security/production-readiness`.

Method: read of the Flutter client, Android and iOS release configuration, and the dependency lockfile, plus non-destructive observations of the public API origin. OWASP MASVS and the OWASP API Security Top 10 were used as checklists, not as a certification.

Live negative tests, load tests, and device profiling were not run against production. Where a control was not executed, the status is NOT TESTED.

## Summary

The customer app already treats the backend as the authority for prices in the checkout request it builds. Checkout does not send a total. Tokens are not written to `SharedPreferences`. Authenticated calls opt in, and an authenticated 401 clears the session.

The application is not production-ready. The largest gaps are outside the Flutter tree: public Swagger, unverified server authorization, no published checkout idempotency, debug release signing, a shared-hosting certificate, and no measured capacity.

No confirmed critical exploit was produced. Several issues would be critical if the server is missing authorization or price checks. Those were not proven, and they were not probed on production.

## Findings

### High — release builds are debug-signed unless a local keystore is supplied

File: `android/app/build.gradle.kts`.

Evidence: the release build type used the debug signing config. Play will not treat that as an upload key.

Impact: a store release cannot be published safely from the current default.

Change: if `android/key.properties` exists, release signing uses it. If it does not, local release runs still use the debug key so the existing developer flow keeps working. `tool/build_release_appbundle.sh` refuses to run without `key.properties`. No keystore was created or committed.

Verification: code review. A signed bundle was not built. Status: partially mitigated, still open for store upload.

### High — public Swagger and unverified admin authorization

See `API_SECURITY_REPORT.md`. Swagger returned 200. Admin routes were not called.

Status: open, backend. NOT TESTED.

### High — application id is still `com.example`

Android `applicationId` is `com.example.luqma_app`. The iOS bundle id is `com.example.luqmaApp`. Both match the committed Firebase config.

Impact: a store may reject `com.example`, and changing it later breaks upgrades and Firebase.

Change: not made. Changing it without new Firebase apps and a store decision would break the tested Android build.

Status: open, release process.

### Medium — customer addresses are cached in plaintext preferences

File: `lib/features/address/data/repositories/address_snapshot_cache_impl.dart`.

Evidence: the snapshot stores label, title, district, city, details, and coordinates under `address_snapshot_v1` in `SharedPreferences`. It is cleared on logout.

Impact: a backup, or a local attacker with app-data access, can read the last address. The cache exists so Home can open without waiting on secure storage.

Change: `android:allowBackup="false"`, plus backup rules that exclude the Flutter preference file and the secure-storage preference files. The cache was not moved, so the warm start is unchanged.

Verification: manifest review. A restore test was NOT TESTED.

### Medium — TLS pinning is not enabled

The live leaf is a Let's Encrypt wildcard for `*.runasp.net`, expiring 2027-03-04. The app team does not control that certificate. Pinning it would break customers at the next rotation and would not distinguish Luqma from other sites on the same host.

Change: cleartext is forbidden, user-installed CAs are not trusted, and the production client refuses a non-HTTPS or off-host URI. Pinning was not wired into the request path.

Verification: unit tests for the URL policy. A device interception test was NOT TESTED.

### Medium — release obfuscation and R8 are prepared, not enabled

`tool/build_release_appbundle.sh` is the release command with `--obfuscate` and `--split-debug-info=build/symbols/android`. `android/app/proguard-rules.pro` is present. Minify was not turned on, because a shrinker change can break Firebase, maps, or notifications, and no device build was available.

`build/symbols/` is gitignored. No symbols were generated.

Status: open until a device-verified release build.

### Medium — InstaPay has no published payment-confirmation field

The client sends `paymentMethod: 1` and does not send or invent a paid flag. The published schemas have no paid or payment-status property.

Impact: if the server treats method `1` as paid, orders can be fulfilled without a transfer. That server behavior is NOT TESTED.

Status: open, backend. Client contract preserved.

### Medium — login may be sent more than once

Login is marked idempotent so a sleeping host can be retried. A receive timeout can therefore produce a second login. Extra attempts are capped at two.

Change: not removed. The retry delay is now exponential with jitter. Checkout remains non-retriable.

Verification: retry unit tests. Live login retry count NOT TESTED.

### Low — diagnostic logs could include exception text in release

Change: `logDiagnostic` does not evaluate the message when diagnostics are off. `main.dart` also replaces `debugPrint` in release. Bearer tokens are redacted if a debug string is printed.

Verification: unit test. A release logcat capture was NOT TESTED.

### Low — favorite ids were interpolated into the path

`Remove` and `IsFavorite` now encode the id. A slash can no longer change the path. Normal ids are unchanged.

### Low — unused admin path constants shipped in the client

`GetAllUsers`, `GetUserById`, `ArchiveUser`, and `UnarchiveUser` were declared and never called. They were removed. This does not disable the server routes.

### Informational — Firebase client configuration is in the repo

The Firebase client files contain client API keys. Those are not private signing keys. They should be restricted in Google Cloud by package name and certificate. Restriction status is NOT TESTED. The values are not repeated here.

No private key block was found in the current tree. Git history was not rewritten.

### Informational — integrity signals and exported components

Play Integrity, App Attest, and root or jailbreak blocking were not added. They need a server verifier, and a client-only block would reject legitimate customers.

`MainActivity` is exported because it is the launcher. `taskAffinity` is empty. There is no custom URL scheme. Notification taps do not navigate to a raw URL from the payload.

iOS arbitrary loads are explicitly disabled. New keychain writes use `first_unlock_this_device` and are not synchronized. A locked-device notification test was NOT TESTED.

## Dependencies

No package was upgraded. `flutter_secure_storage` 11 can make older Android ciphertext unreadable if an install skips the v10 migration. It was left at the locked 10.3.4 line.

A CVE database was not treated as a pass or fail score. A version number without an advisory match is not a finding.

## Verification in this environment

- Flutter 3.50.2, Dart 3.14.2.
- `flutter analyze`: 426 info findings. No error was reported in the new security files. Most infos are Flutter 3.50 deprecations of `package:flutter/material.dart` across the existing tree. They were not mass-edited.
- `test/security`: 16 tests passed.
- Full `flutter test`: see `docs/testing/QA_REPORT.md`.
- k6 guard: production host refused; a non-production name accepted. No scenario was run against production.
- Android bundle: not built. No store keystore was available, and a debug-signed bundle is not a production result.
- Profile and release frame timing: NOT TESTED.
