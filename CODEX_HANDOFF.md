# Codex handoff

Current archive baseline `3ccd21485a68176069b01a2b5aa94bbd2ada7350` on `security/final-hardening`. The additional changes are applied to this source archive. Read [the final production readiness report](docs/FINAL_PRODUCTION_READINESS.md) for verification results, the cache policies and changed paths. Use [local setup](LOCAL_SETUP.md) and the updated [Android device checklist](docs/security/ANDROID_DEVICE_CHECKLIST.md) for the first verification on Fedora. No GitHub authentication, push, or merge was performed for this archive.

The previous audit remains useful for its historical context. Its commit references and counts describe its own snapshot.

<details>
<summary>Previous audit at 98ccd18</summary>

Snapshot: `98ccd18e280eaa9b00dc2305de0d38f8370e6316`  
Branch: `security/production-readiness`  
Parent of the branch: `main` at `9e347d87c680ee562fca08c4976a268dda67fd27`  
Date of the last audit result: 2026-12-10  
This zip has no `.git` directory. The four commits below are already applied in the tree. Do not redo them.

The owner is satisfied with the current client security, performance, and reliability work and with the 1,450 automated tests. Continue on Fedora with the Android SDK and a physical Android device. Do not restart the audit. Do not push. Do not change the application id, Firebase configuration, API contracts, branding, UI/UX, checkout field names, or payment codes.

## Commits already in this tree

| Commit | Subject |
| --- | --- |
| `64d2526` | Harden the client for production review without claiming unmeasured capacity |
| `1a469b2` | Record the passing suite and close the remaining client gaps |
| `ff6997e` | Add the full-journey load scenario and Fedora release handoff |
| `98ccd18` | Bound public reads and tighten untrusted client launches |

`98ccd18` is the tip. It was not pushed. GitHub authentication was not available in the audit environment, and it must not be attempted from this handoff.

## What the audit completed

The work was a Flutter client review plus safe, backward-compatible client changes. It was not a penetration test, not a backend review, and not a capacity test.

Completed and already in this tree:

- Production API client refuses cleartext, off-host URLs, and redirects. User-installed CAs are not trusted for that client. The current shared hosting certificate was not pinned.
- Android backup of session and address preferences is disabled. Release diagnostics do not evaluate log messages. Bearer tokens are redacted if a debug string is printed.
- Favorite ids are path-encoded. Unused admin account path constants were removed from the client. That does not disable the server routes.
- Checkout POST still disables automatic retry. Payment method stays `0` for cash and `1` for InstaPay. The client does not send a price total and does not mark InstaPay paid.
- Retry backoff for retriable calls uses exponential delay with jitter. Login may still retry a sleeping host, capped at two extra attempts. Checkout is not in that class.
- Release signing can read a local `android/key.properties`. No keystore was created. R8 stays off until a device build is verified.
- k6 scenarios A–H exist, including H at `tests/load/k6/scenarios/h_full_customer_journey.js`. They refuse `*.runasp.net`. A local mock proved script shape only.
- Public catalog GETs for the same URL share one in-flight future through `InFlightRequestGate`. The result is not stored. Customer cart, orders, and checkout are not on that gate.
- Restaurant search typing prefetches at most two more pages. Submitting the field still walks the remaining pages. No new pagination parameter was invented.
- Order tracking and the orders list no longer reread the whole loaded history on every tick.
- HTTP 429 on checkout is labeled rate-limited, carries `Retry-After`, and is not retried.
- External https launches reject userinfo and non-default ports. Phone launches accept only a dialable number. Network and order images reject cleartext and protocol-relative URLs. InstaPay links still require `https://ipn.eg` and now also reject userinfo and a non-default port.
- Android package visibility includes `tel`. iOS query schemes include `tel` and `https`.
- Logout clears the in-memory image cache after the address snapshot is cleared.
- Parser tests cover synthetic catalogs of 100, 500, 1,000, and 10,000 store rows, a large menu, long Arabic and English names, a bad row, and a malformed envelope. That is a parser test, not production traffic.

No Base64 wrapper, reversible encryption, or embedded key was added to hide the API. Obfuscation does not hide `ApiConstants.baseUrl`.

## Test result to trust

On the audit machine, after `98ccd18`:

- `flutter test --no-pub`: 1,450 passed, 0 failed, exit 0.
- `flutter analyze --no-pub`: 425 info, 0 errors, 0 warnings. Flutter 3.50.2. The infos are mostly `deprecated_member_use` for `package:flutter/material.dart`, missing braces, and `prefer_const_constructors`. They were not mass-edited. They are not a launch defect by themselves.
- Local k6 workload script: 3 journeys, 39 requests, 0 failed checks, against `127.0.0.1` only. The mock was stopped. This is script correctness, not capacity.

The earlier full suite, before the last commit, was 1,435 passed and 426 analyzer infos. `docs/PRODUCTION_READINESS.md`, `docs/testing/QA_REPORT.md`, and `docs/security/ANALYZE_FINDINGS.md` still describe that earlier run. Do not "correct" those files unless the owner asks. Do not cite 1,435 as the result of `98ccd18`.

## Known limitations

Label each item as written. Do not upgrade a label without new evidence.

| Issue | Status |
| --- | --- |
| HTTPS, host, redirect, image, dialer, and InstaPay URL checks | FIXED AND VERIFIED by unit tests. Device interception is NOT TESTED. |
| In-flight public catalog sharing, search page budget, order refresh budget, 429 mapping | FIXED AND VERIFIED by unit tests. |
| Android `tel` query and iOS `tel`/`https` query schemes | FIXED BUT REQUIRES DEVICE VERIFICATION. |
| Logout image-cache clear | FIXED BUT REQUIRES DEVICE VERIFICATION. |
| Release APK, AAB, obfuscation symbols, and signing | NOT TESTED. No Android SDK and no keystore were available. |
| R8 | Left off on purpose. NOT TESTED. Do not enable it before the R8-off release install passes the device checklist. |
| Application id `com.example.luqma_app` and iOS `com.example.luqmaApp` | Open release-process issue. Do not change them in this continuation. |
| Firebase client key restriction by package and certificate | NOT TESTED. The client files are included because the app needs them. They are not server secrets. Do not paste them into chat. |
| Customer token versus admin routes, IDOR, price authority, checkout idempotency, InstaPay reconciliation | BACKEND REQUIRED. NOT TESTED. Not probed on production. |
| Public Swagger, HSTS, health check, server rate limits | BACKEND REQUIRED. NOT TESTED. |
| Scenario C, scenario H, and scenario D on staging | NOT TESTED. Do not collapse them into one "1,000 customers" claim. |
| FPS, battery, Android memory, startup time | NOT TESTED. |
| Dependency CVE database | NOT TESTED. `pubspec.lock` was not upgraded. |

A lost checkout response can still be ambiguous. The app does not send the POST again. The server still needs idempotency or reconciliation before anyone can claim a duplicate is impossible. That guarantee is BACKEND REQUIRED.

## Exact remaining tasks

Do these. Do not expand them into a new audit.

1. Open this extracted tree. Run `flutter pub get`. Do not edit `pubspec.yaml` or `pubspec.lock` unless a build is blocked and the owner approves the dependency change.
2. Run `flutter doctor -v`. Stop if the Android toolchain is missing. Install the SDK. Do not invent a keystore password in a committed file.
3. Create `android/key.properties` locally from `android/key.properties.example` only when a real upload key exists outside the tree. Confirm it is not inside the zip you ship onward.
4. Build the obfuscated release APK and AAB with the commands in `LOCAL_SETUP.md`. R8 stays off. If the build is signed with the debug key, stop.
5. Install that APK on a physical Android device. Complete every row in `docs/security/ANDROID_DEVICE_CHECKLIST.md`. Add the dialer and logout-cache checks from `LOCAL_SETUP.md`.
6. Capture logcat during login, checkout, and logout. Fail the run if a token, password, or keystore password appears. Firebase client keys in the binary are expected. A private key is not.
7. Repeat `flutter test` on Fedora if you need a local confirmation. The expected comparison point is 1,450 passed, not a new feature pass. Do not weaken an assertion to make a failure disappear.
8. Run k6 only against loopback, for script checks, or against a staging host the owner names. Never against production. Record scenario C, H, and D separately. A skipped login or a dry-run checkout is not an authenticated or checkout result.
9. Leave backend items in `docs/security/BACKEND_REQUIREMENTS.md` as backend work. Do not fake them in the client.
10. Do not push, do not open a pull request, and do not merge unless the owner does that themselves.

## Device tests that must be repeated

The Linux suite does not cover any of these. Mark a row only after the physical device does it.

- Register or log in on staging, then log out. The session must end. A wrong password must not reveal a token.
- Force-stop and reopen. The session should still be valid. Uninstall should clear it.
- Send one staging notification. It must arrive in the foreground and background. Tap it. It must open the intended screen, not a blank route.
- Open a restaurant map. The marker must match the restaurant.
- Search in Arabic and English. An empty query must not crash.
- Open home, a category, a restaurant, and a menu item. Prices must match staging. There is no separate product-details request to invent.
- Add to cart, change quantity, leave, and return. Quantity must stay within the existing limit.
- Place one cash order. The app must not send a client price. A second tap must not create a second order from a client retry.
- Start InstaPay. The app must show pending and must not mark it paid.
- Turn the network off during cart and during checkout, then restore it. Checkout must not silently retry into a duplicate.
- Reboot the phone. Session and language should remain.
- Arabic must stay RTL. English must stay LTR. Colors, logos, and animations must stay as they are.
- Tap a phone number. The dialer must receive only that number.
- Log out and sign in as another account. The previous account's images, cart, and address must not remain.

## Do not claim

- Production capacity.
- Backend security.
- A measured FPS, battery, memory, or startup number.
- That staging scenarios C, H, or D passed.
- That a local mock run of 3 journeys stands for 1,000 customers.

</details>
