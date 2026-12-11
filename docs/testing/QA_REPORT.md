# QA report

Date: 2026-12-10. Environment: Flutter 3.50.2, Dart 3.14.2, Linux x64. No Android emulator, no iOS simulator, and no physical device were available. Maestro was not installed. Device integration tests were not run.

The Android application was already manually tested by the team before this audit. This report does not repeat that as a new result, and it does not claim those manual checks were repeated here.

## Commands

| Command | Result |
| --- | --- |
| `flutter analyze` | Completed. 426 info findings. No error was reported in the new security files. The infos are mostly Flutter 3.50 deprecations of `package:flutter/material.dart` across the existing tree. They were not rewritten. |
| `flutter test test/security` | Passed. 16 tests. |
| `flutter test --reporter compact` | First run: 1431 passed, 2 failed, 0 skipped. 167 minutes 43 seconds. See below. |
| `flutter test --no-pub --reporter compact` | Follow-up run: 1435 passed, 0 failed, 0 skipped. 206 minutes 11 seconds. |
| Device integration / Maestro | NOT TESTED |
| Profile or release frame timing | NOT TESTED |
| k6 scenarios A-G | NOT RUN against staging or production. Guard behavior was checked locally. See `docs/performance/LOAD_TEST_REPORT.md`. |

## New automated cases

`test/security/api_transport_security_test.dart`

- HTTPS base URL, rejection of HTTP and credentialed URLs.
- Host and port allow rule.
- Production client does not follow redirects.
- Off-host and cleartext requests are blocked before send.
- Backoff grows and stays capped.
- A non-idempotent POST is not retried after a receive timeout.
- Checkout with retry disabled is not retried on a connection timeout.
- A GET is retried only up to the configured limit.
- Disabled diagnostics do not build the message.
- Bearer values are redacted.

`test/security/checkout_and_cart_security_test.dart`

- Payment methods stay 0 and 1. The string `instaPay` is not a wire value.
- Checkout JSON is limited to the existing fields and does not contain price, quantity, discount, fee, or paid keys.
- Negative quantity and a blank menu-item id do not become a request model.
- A slash in a favorite id is encoded.
- The customer constants exercised by that test do not include the removed admin account routes.

Existing checkout, InstaPay, and favorite data-source tests were run with the security tests. They passed in that targeted run.

## Not executed on a device

Splash, registration, login, home, restaurant browsing, categories, search, product details, add-ons, cart, offers, checkout, address, map permission, payment selection, order tracking, notifications, deep links, profile, logout, and account deletion were not re-run on a device.

Airplane mode, slow network, expired session, server errors, invalid JSON, missing fields, empty data, rapid taps, process death, background and foreground, denied permissions, low memory, screen size, and Arabic/English layout were NOT TESTED on a device. Some have existing widget tests. A widget test is not a device test.

## Server negative cases

The Dart tests lock the client contract. They do not prove the server. The following remain NOT TESTED against a live API:

- Price, quantity, add-on, discount, and delivery-fee manipulation
- Expired offer, invalid restaurant, closed restaurant, deleted product
- Another customer's order or address
- Invalid status transition
- Duplicate and concurrent checkout
- Payment-method confusion and a wrong total
- Price change while the item is in the cart

## Full suite

`flutter test --reporter compact` on Flutter 3.50.2 finished with 1431 passed, 2 failed, and no skipped tests. Wall time was 167 minutes 43 seconds. The command was not given `--no-pub`. `pubspec.lock` was unchanged after the run.

The two failures were both in `test/features/account/presentation/pages/account_page_profile_test.dart`:

- `long email and phone do not overflow (en)`
- `long email and phone do not overflow (ar)`

The failure was not an overflow exception. On a 320 by 720 surface with a 1.5 text scale, `tester.ensureVisible` uses a zero-duration scroll and does not layout before the next call. The following `tap` used an off-screen offset (`y` 1067), so the overview tile never opened and the long email was not in the tree. `AccountPage` was not modified. The assertions were not removed or weakened.

The same file now settles one frame after `ensureVisible` and before `tap`, using the existing bounded `_settle` helper. `pumpAndSettle` was not used, because a loading indicator in this page animates forever. A targeted re-run of that file, with `--no-pub`, passed all 15 tests, including both overflow cases. The other 1,418 tests were not re-run after that test-only change.

## Follow-up full suite

After the overflow-test fix, and after the later redirect and diagnostic-log fixes, `flutter test --no-pub --reporter compact` was run again on Flutter 3.50.2. It finished in 206 minutes 11 seconds with **1435 passed, 0 failed, 0 skipped**. Exit code 0. `pubspec.lock` was not changed.

The count is two higher than the first run because two security tests were added: redirects are off on the request before it is sent, and diagnostic redaction covers passwords, phones, emails, and JWT-shaped values. The two tests that failed in the first run passed in this run. No assertion was removed.

This is a widget and unit suite on Linux. It is not a device test, not a penetration test, and not a capacity test. Those 1,418 had already passed.
