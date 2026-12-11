# Luqma final hardening

The starting tree is `3ccd21485a68176069b01a2b5aa94bbd2ada7350` on `security/final-hardening`. The import retains the previous audit implementation, including the HTTPS/redirect guards, debug redaction, public read sharing, checkout exclusion from retry, order refresh optimization, and all k6 scenarios. The older `98ccd18` Git object was unavailable in the checkout, so the import was checked against its audit documentation and the implementation at the verified baseline. The previously tracked `FETCH_HEAD` was a zero-byte import artifact and is omitted. This delivery preserves the application identifiers, Firebase client settings, Android click-action filter, platform projects, API fields, and cash/InstaPay mapping.

## Reported issues

| Issue | Evidence and implementation | Status |
| --- | --- | --- |
| Blank startup or return from background | Startup previously awaited plugin work before calling `runApp`. The existing animated Splash now draws first. Preferences, secure-storage restoration and startup Firebase initialization have independent bounds. Asset preload and push startup are outside the UI gate. Timed-out credential reads leave the session intact and can retry. Active orders refresh silently when their visible screen resumes. The reported Android predraw warning alone cannot identify why the physical device stalled. If Firebase initialization exceeds its 12-second bound, this launch can continue without push setup and a later process start can try again. | **FIXED AND VERIFIED** for the client paths under test. **FIXED BUT REQUIRES DEVICE VERIFICATION** for the intermittent Android symptom. |
| HTTP 400 on MenuCategory | The documented anonymous endpoint takes a real store UUID and `onlyActive=true`. The old transport could omit `storeId` for an empty scope. The client now rejects invalid/missing UUIDs before HTTP, sends the valid normalized ID and typed boolean, and retains the existing section-level retry and product loading. Controlled tests exercise 400 and exact query serialization. The device log omitted request parameters and response details, so the production 400 cannot be attributed conclusively. | **FIXED AND VERIFIED** for the client request and failure handling. Persistent 400 for a valid request is **BACKEND REQUIRED** to investigate with the sanitized request and response. |
| New notification showing a 2023 date | Foreground local presentation previously let Android choose the time. It now uses a valid explicitly zoned `createdAt` or 10/13-digit Unix timestamp if supplied, then Firebase `sentTime`, then the receipt timestamp for newly received messages. The UTC epoch goes to Android, which presents it in the device timezone and locale. Real historical instants stay historical. There is no client history renderer or hardcoded 2023 date in this pipeline. Android's native background and terminated notification rendering remains in place. | **FIXED AND VERIFIED** for foreground parser and presenter wiring. **NOT TESTED** for the reported physical Android timestamp. If a fresh push supplies an old valid `createdAt` or native event time, correcting it is **BACKEND REQUIRED**. |

## Cache policies

| Data | Storage and freshness | Revalidation and invalidation |
| --- | --- | --- |
| Main categories | Existing small, bounded SharedPreferences snapshot. It repaints on entry and the visible Home already rechecks every 3 minutes. | A successful API list replaces the snapshot and uses the server's active flag and display order. Missing or corrupt snapshots recover through the existing retry. |
| Cuisines | Public JSON disk, 24 hours. | Stale hits return immediately and refresh the disk in the background. The next read gets the updated response. |
| Restaurant lists | Public JSON disk, 5 minutes by filter, page, and search origin. | Open Now requests bypass the disk. A background refresh updates the next read. |
| Restaurant details and availability | Public JSON disk and memory for browsing, 30 seconds in the app. | Forced order validation bypasses those snapshots. |
| Menu pages and categories | Public JSON disk, 5 minutes by store, filters and page, with existing menu memory/capped category snapshots. | Stale menu pages refresh disk for the next read. The category screen uses its existing displayed snapshot while the category request awaits revalidation. Global favorites lookup stays live. |
| Advertisements | Public list JSON disk, 1 minute. | Revalidates on load if expired. Destination lookup stays live. |
| Offers, cart, addresses, orders, payment and profile | Existing scoped services. Offers use authenticated reads. | These responses are outside the shared disk cache. The app never treats cached browsing data as checkout authority. |
| Main Category and Cuisine image bytes | Native public disk, up to 30 days fresh. | The real `iconUrl` or `imageUrl` accepts HTTPS and opted-in API-relative paths. A different URL uses a different cache key, so the previous artwork is never used for the new URL. Old disk files age out of the bounded cache. |
| Store logo, cover, product and public promotion bytes | Native public disk, up to 7 days fresh. | Shows cached bytes during conditional refresh. ETag and Last-Modified are used when supplied. Missing or rejected artwork gets the existing themed fallback. Web uses its existing browser image cache. |

Native JSON and image caches contain versioned SHA-256-keyed files under the application cache directory. Entries are written atomically. Each namespace holds up to 256 entries, with a 16 MiB JSON budget and a 64 MiB image budget. JSON stale fallback is limited to seven days. Oversized, unreadable or invalid entries can be replaced automatically. Failed refreshes and incomplete list parses do not replace valid entries. SharedPreferences snapshots are limited to 16 KiB each with at most 24 menu snapshots. Images use up to four concurrent downloads, a 5 MiB transfer limit, validation before caching, and a device-sized decode width capped at 1,024 px. Native downloads pass no API credentials and do not follow redirects. Browser image redirects are governed by the browser. The OS can reclaim application caches. The in-flight deadline releases the shared key but does not cancel an already-started network request. Transport timeouts still apply. Checkout verification bypasses the browsing snapshot and retains the original server request shape.

Bundled assets had hidden latency for categories that used local artwork. Homemade Food depended on an uncached remote image. The shared persistent path now applies to all categories without category-name mappings. The card rail, typography, colors, and spacing remain as in the existing widgets. Server order supersedes the previous client-side name ranking.

## Client verification and backend ownership

- **FIXED AND VERIFIED** by local regression coverage for catalog request sharing and cleanup, scoped payload checks, notification authorization, and the client checkout retry and payment rules. API hosts remain discoverable in a compiled client. No reversible encoding, certificate pinning, signing key, or new backend credentials were added.
- **BACKEND REQUIRED** for tenant authorization, order ownership across all backend routes, calculation of totals and discounts, idempotency following an ambiguous checkout response, InstaPay reconciliation, rate limiting, and secure notification token unbinding. Android can show a native push while Flutter is absent. Clearing local bindings cannot replace server-side revocation or safe backend notification content.
- **NOT TESTED** for dependency advisory completeness, signed APK/AAB, R8, obfuscation on device, Firebase key restrictions by signing certificate, real production payment, device FPS, memory, battery and startup latency. Existing release signing and R8 configuration were preserved. Device cases are listed in the [Android checklist](security/ANDROID_DEVICE_CHECKLIST.md).

## Automated verification

| Check | Result |
| --- | --- |
| Full Flutter suite | **FIXED AND VERIFIED** on Linux. `flutter test --no-pub --concurrency=5 --reporter expanded` exited 0 with **1,468 passed, 0 failed**. The suite took 81 seconds wall clock in the container. It includes startup/timeout, catalog request and cache, image byte revalidation, timestamp and notification deep-link, checkout, synthetic restaurant pages up to 10,000 rows, large menu, cart, maps, and navigation tests. It used test doubles for external Luqma and Firebase services. |
| Flutter analyzer | Completed with **0 errors, 0 warnings, 233 info notices**, exit 1 because of info notices. |
| SDK and lockfile | Flutter **3.44.0** and Dart **3.12.0**. The archive preserves the imported dependency versions and makes `crypto` and `path_provider` direct at their existing versions. `flutter pub get --offline --enforce-lockfile` on the archive's lock exits 65 with the 3.44 SDK. The separate 3.44 test copy resolved five SDK-constrained packages (`intl` 0.20.2, `matcher` 0.12.19, `meta` 1.18.0, `test_api` 0.7.11, `vector_math` 2.2.0). Enforcing that separate resolution exited 0. No dependency versions were upgraded in the delivered source. |
| k6 | **FIXED AND VERIFIED** for the local harness. k6 0.57.0 passed all three loopback checks. Basic flow 11/11, full journey 11/11, workload 33/33 checks across 3 journeys and 39 requests. All eight scenario configurations passed init-only inspection with a reserved dummy hostname, and all eight rejected the production hostname during init-only inspection. **NOT TESTED** for actual production/staging load, for 1,000 actions per minute, for 1,000 newly started journeys per minute, and for 1,000 concurrent customers. |
| Android | Source manifest verification passed for the launcher, `singleTop`, `exported`, and dedicated `FLUTTER_NOTIFICATION_CLICK` action. **NOT TESTED** as an APK. The debug build first failed to resolve Gradle, then encountered a proxy trust error. A retry with the runtime CA obtained Gradle 9.3.1 and reached the build daemon, but timed out after 150 seconds without producing an APK. A follow-up offline Gradle run exited 1 because Android Gradle Plugin dependencies were still missing (including Commons Lang 3.16.0 and JNA 5.6.0). The signed release build was not attempted. No physical device was attached. |
| iOS | **NOT TESTED**. Existing source project, application ID and Firebase configuration preserved. |

## Changed paths

- Modified `CODEX_HANDOFF.md`
- Removed `FETCH_HEAD`
- Modified `LOCAL_SETUP.md`
- Added `docs/FINAL_PRODUCTION_READINESS.md`
- Modified `docs/PRODUCTION_READINESS.md`
- Modified `docs/security/ANDROID_DEVICE_CHECKLIST.md`
- Modified `lib/app/app.dart`
- Added `lib/core/cache/cache_entry.dart`
- Added `lib/core/cache/public_cache.dart`
- Added `lib/core/cache/public_cache_io.dart`
- Added `lib/core/cache/public_cache_stub.dart`
- Added `lib/core/cache/public_catalog_cache.dart`
- Added `lib/core/cache/public_image_cache.dart`
- Added `lib/core/cache/public_image_transport_io.dart`
- Added `lib/core/cache/public_image_transport_stub.dart`
- Modified `lib/core/di/service_locator.dart`
- Modified `lib/core/network/inflight_request_gate.dart`
- Added `lib/core/notifications/notification_time.dart`
- Modified `lib/core/notifications/push_notification_platform.dart`
- Modified `lib/core/notifications/push_notifications_service.dart`
- Modified `lib/core/widgets/app_network_image.dart`
- Modified `lib/features/authentication/presentation/cubit/auth_session_cubit.dart`
- Modified `lib/features/authentication/presentation/cubit/auth_session_state.dart`
- Modified `lib/features/catalog/data/datasources/store_discovery_remote_data_source.dart`
- Modified `lib/features/catalog/data/datasources/store_menu_remote_data_source.dart`
- Modified `lib/features/catalog/data/repositories/category_snapshot_cache_impl.dart`
- Modified `lib/features/catalog/data/repositories/store_details_repository_impl.dart`
- Modified `lib/features/catalog/presentation/widgets/catalog_choice_selector.dart`
- Modified `lib/features/home/data/datasources/home_ads_data_source.dart`
- Modified `lib/features/home/presentation/widgets/home_categories.dart`
- Modified `lib/features/orders/presentation/my_orders_page.dart`
- Modified `lib/features/orders/presentation/order_cubits.dart`
- Modified `lib/features/orders/presentation/order_details_page.dart`
- Modified `lib/features/splash/presentation/pages/splash_page.dart`
- Modified `lib/main.dart`
- Modified `pubspec.lock`
- Modified `pubspec.yaml`
- Added `test/app/application_first_frame_test.dart`
- Added `test/app/auth_session_startup_recovery_test.dart`
- Added `test/core/cache/public_catalog_cache_test.dart`
- Added `test/core/cache/public_image_cache_test.dart`
- Added `test/core/network/inflight_request_gate_timeout_test.dart`
- Modified `test/core/notifications/android_push_reliability_test.dart`
- Added `test/core/notifications/notification_time_test.dart`
- Modified `test/core/widgets/app_network_image_test.dart`
- Modified `test/features/catalog/data/store_menu_remote_data_source_test.dart`
- Modified `test/features/home/presentation/pages/home_main_categories_test.dart`
- Modified `test/features/home/presentation/widgets/home_categories_test.dart`
- Modified `test/features/home/presentation/widgets/home_sections_test.dart`
