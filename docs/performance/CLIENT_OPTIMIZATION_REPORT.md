# Client optimization pass

Date: 2026-12-10. Branch `security/production-readiness`, continued from `ff6997e`. This pass changes client behavior only. It does not change the application id, Firebase files, colors, branding, animations, or API contracts. It does not claim a backend security pass or a production capacity result.

## What was implemented

| Change | Status |
| --- | --- |
| External https launches reject cleartext, userinfo, and non-default ports. Promo links use that rule. | FIXED AND VERIFIED by unit tests |
| Phone launches accept only a dialable number. Newlines and extra schemes are refused. | FIXED AND VERIFIED by unit tests |
| Order images accept relative paths on the API host, or absolute https URLs. Cleartext and protocol-relative URLs are not loaded. | FIXED AND VERIFIED by unit tests |
| Network images are https-only. | FIXED AND VERIFIED by the existing image widget test, with extra cases |
| InstaPay links still require `https://ipn.eg` and now also reject userinfo and a non-default port. | FIXED AND VERIFIED by existing InstaPay tests plus the helper |
| Android package visibility includes `tel` so the existing call buttons can find a dialer. iOS query schemes include `tel` and `https`. | FIXED BUT REQUIRES DEVICE VERIFICATION |
| Public catalog GETs for the same URL share one in-flight future. The result is not stored, so checkout still reads the server. | FIXED AND VERIFIED by a unit test |
| Typing in restaurant search prefetches at most two more pages. Submitting the field still walks the remaining pages. | FIXED AND VERIFIED by a cubit test |
| Order tracking remembers the page and reads a few pages per refresh instead of the whole history every 10 seconds. | FIXED AND VERIFIED by a cubit test |
| The orders list refreshes page 1 and one older loaded page per tick, instead of every loaded page. | FIXED AND VERIFIED by a cubit test |
| HTTP 429 on checkout is labeled rate-limited, carries Retry-After, and is not retried. | FIXED AND VERIFIED by a mapping test and a checkout cubit test |
| Logout drops the in-memory image cache after the address snapshot is cleared. | FIXED BUT REQUIRES DEVICE VERIFICATION |
| Store and menu parsers accept 100, 500, 1,000, and 10,000 synthetic store rows, a 1,000-item menu, long names, a bad row, and a malformed envelope. | FIXED AND VERIFIED on this machine. This is a parser stress test, not production traffic. |
| A store card with long Arabic and English names does not overflow in a widget test. | FIXED AND VERIFIED in the widget test |
| Local k6 workload script generated 3 full journeys and 39 requests against `127.0.0.1:18082`, with 0 failed checks. The mock was stopped. | Script correctness only. NOT a capacity result. |

## What this pass does not prove

| Claim | Status |
| --- | --- |
| Backend authorization, price authority, idempotency, or payment reconciliation | BACKEND REQUIRED. NOT TESTED |
| 1,000 API actions per minute on staging | NOT TESTED. Scenario C was not run |
| 1,000 newly started journeys per minute on staging | NOT TESTED. Scenario H was not run |
| 1,000 concurrent customers | NOT TESTED. Scenario D was not run |
| FPS, battery, Android memory, or device startup time | NOT TESTED. No device profile was captured |
| Release APK or AAB | NOT TESTED. No Android SDK and no signing key in this environment |
| Dependency CVE database | NOT TESTED. Packages were not upgraded. `pubspec.lock` was not changed |

## Payment mapping

Cash remains `0`. InstaPay remains `1`. The client still does not mark InstaPay paid from the selection alone. A lost or rate-limited checkout is not sent again. Whether the server created one order is BACKEND REQUIRED.
