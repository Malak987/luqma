# Analyzer findings

Date: 2026-12-10. Command: `flutter analyze --no-pub`. Flutter 3.50.2. The run took 775.3 seconds and exited 1 because issues were reported. There were no errors and no warnings.

426 informational findings. The count is the same 426 reported before this follow-up. The files changed in this follow-up did not add or remove an info. None of the 426 were rewritten. A mass edit would touch screens, tests, and notification code that this branch is required to preserve.

## Counts

| Code | Count | Production stability | Security | Performance |
| --- | --- | --- | --- | --- |
| `deprecated_member_use` | 209 | No current failure | No | No measured effect |
| `curly_braces_in_flow_control_structures` | 130 | No | No | No |
| `prefer_const_constructors` | 69 | No | No | Not a launch bottleneck |
| `unnecessary_import` | 7 | No | No | No |
| `prefer_const_literals_to_create_immutables` | 3 | No | No | Not a launch bottleneck |
| `avoid_print` | 3 | No, not in the app | No secret logged | No |
| `use_build_context_synchronously` | 2 | Not a demonstrated crash | No | No |
| `prefer_const_declarations` | 2 | No | No | No |
| `annotate_overrides` | 1 | No | No | No |

## What does not affect the launch

`deprecated_member_use` is 196 imports of `package:flutter/material.dart`, which Flutter 3.50 wants replaced with `package:material_ui/material_ui.dart`. The old import still resolves. Replacing it across the tree would be a wide mechanical edit with no security fix and a real chance of a compile or behavior change. It was not done.

The other deprecations still execute on this SDK:

- `TickerMode.of` in four widgets. The replacement is `valuesOf`. Current animation behavior was left as tested.
- `FirebaseMessaging.onTokenRefresh`, `getToken`, and `deleteToken` in `push_notification_platform.dart`. The plugin marks the newer register API as the replacement. The current calls are how notifications already work. They were not switched, because a token-API change without a device test can drop Firebase delivery.
- `cacheExtent` on a store details list. The replacement is `scrollCacheExtent`. No frame time was measured, so this is not a proven performance defect.
- `activeColor` on one switch. The replacement splits thumb and track colors. Changing it would be a visual edit. It was left.

`curly_braces_in_flow_control_structures`, `unnecessary_import`, `prefer_const_declarations`, and the missing `@override` on `roadTrip` are style. They do not change runtime behavior.

`prefer_const_constructors` and `prefer_const_literals_to_create_immutables` ask for canonical instances. That can avoid a small allocation. It does not change network, checkout, or the unmeasured 1,000-customer question. It is not a production performance finding.

`avoid_print` is only `tool/probe/main.dart`. That file is not imported by the app. It prints whether a local map still contains an `Authorization` key after a strip. It does not print a customer token. It is not in the release binary.

## The two context lints

Both are in `_CheckoutReviewPageState` in `checkout_review_page.dart`, at the `context.read` and `ScaffoldMessenger.of(context)` after an awaited confirmation. The method returns when `mounted` is false before either use. The analyzer does not treat `mounted` inside a compound condition as a guard, so it reports the check as unrelated. The control flow still returns first. This was not changed. Checkout UI and the submit path stay as they were. It is not classified as a production crash.

## What would be a real finding, and was not in this list

No error. No warning. No insecure-random, no cleartext URL, no leaked secret, and no dead-null assertion in the 426. Those would have been errors or warnings, or a different info code. They are not present.

A future Flutter release can remove the deprecated material export and the deprecated Firebase token methods. That is maintenance risk, not a defect in the binary this SDK builds. Do not treat 426 infos as 426 production defects, and do not treat a clean count as a penetration test.
