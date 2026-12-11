# Luqma startup preload

This change starts from the previously delivered and device-tested startup hardening. The exact local baseline is `708306b`, which includes the archive's `3ccd214` base, the final hardening changes, and the follow-up Dart cache type fix.

## What caused the extra wait

The splash previously waited for its animation and local dependencies. It then mounted a new app tree. Only then did session restoration start, followed by address restoration. Once the address gate opened, the shell created the Home, ads and cart cubits. Home began profile and Main Category reads on its first frame, then derived the Restaurants category and delivery origin for the preview. Advertisements and cart started when their shell providers were accessed. The offer tickets started their fetch in their own widget. Home image widgets did their first persistent read and Flutter decode when that page was built. Cuisines were loaded on opening restaurant discovery. This staged work delayed Home even if some responses were cached. The splash source and duration are unchanged. No fixed delay after the animation was required by the Home path.

## Startup now

- The first Flutter frame still draws before plugin initialization. As soon as local dependency setup completes, session restoration starts alongside the unchanged splash. The app does not perform a second restoration when it mounts. The startup preloader is enabled only for completed onboarding and a restored authenticated session.
- The address, Home and advertisement cubits start together. Existing cached data can populate Home immediately. Restaurant results still depend on the correct authenticated customer's selected delivery origin and the actual Restaurants category ID. The address gate and its failure and empty states remain in place.
- The app uses those exact address, Home, ad and cart cubits after the handoff. An authenticated cart read and current Home offer list start once a selected address is available. The offer widget consumes the in-flight result or a completed snapshot and still applies its expiry checks. Profile, address, cart and offers stay in account scope and are dropped when the session ends. The app has an orders shortcut and no unread-notification counter to preload.
- On native platforms, preparation prioritizes the first ad, visible category artwork and first restaurant card, then at most three Cuisine images for the discovery tab. Existing URI validation and disk cache serve the bytes. At most two preparation jobs run concurrently, with at most ten URLs attempted. The handoff stores at most 8 MiB of encoded public image bytes and serves them for at most 20 seconds. The same byte object and width let Flutter reuse decoded artwork where layout constraints match. Cover preparation never gates the transition and preloads bytes without decoding the large cover. Regular widgets retain the existing network and placeholder handling.
- The splash transition never awaits Home API calls, protected sections, images or image decoding. Pending data uses the existing section loading and recovery UI. An expired ad cache can be displayed while the disk entry refreshes. The cache serves its refreshed entry on the next read. Restaurant delivery coverage is still verified by the existing lookup when road routing is configured. No unverified coverage or prices are used for checkout.
- Background and foreground transitions keep the existing navigator and loaded state. Short-lived splash subscriptions and queued image jobs end at handoff, and normal refresh rules remain in place.

## Timing and request observations

| Observation | Result |
| --- | --- |
| Animation assets | Light and dark assets each declare 264 frames at 60 fps, a **4.400 s** animation. The widget test checks the actual controller duration and verifies transition at its end. |
| First Flutter frame | Existing widget test verifies that the splash draws even while dependency setup is hanging. Debug logs also record actual process-to-framework milestones when run on a device. |
| Cached Home handoff | The widget test found categories and a qualified restaurant on the first Home render, with **zero additional simulated time** after the transition, while address and category refreshes and offer loading were still pending. |
| Cold with a slow catalog response | In the widget test, releasing the catalog response after **2 simulated seconds** left the splash playing while restaurant data was already usable. The first Home render contained the preview. A separate test held the catalog response through the entire animation and verified a usable Home shell with a section spinner. |
| Images | The cache test verified that the exact artwork byte object prepared before the handoff was reused without a second download. This is a cache assertion. Physical Android image decode and first-frame timing need device measurement. |
| Startup requests | With one restaurant and a single page in each test repository, the fixture observed **one invocation each** for addresses, Main Categories, stores, scoped Cuisines, ads, offers and cart. These are seven logical read calls. The first Home build repeated none of them. Favorites and Firebase are outside these fixture counts. Actual network traffic can be lower for fresh cache entries, or higher with store/offer pagination, the existing route lookup, errors and retries. The scoped Cuisine lookup is the one optional read brought forward from discovery. |
| Physical before/after | The owner reported approximately **2 seconds** of additional Home loading on the previous build. No physical Android device was used to time this revision. |

## Android verification

1. Build and install the new revision without clearing the original app's cache. Sign in, select an address, and let Home and discovery populate once.
2. Remove Luqma from Recents and restart it. Record the first app frame, first and last animated frames, first populated Home frame, and first displayed banner/category art. Repeat at least five times with the same device and configuration. The existing animation should keep its duration. Check Reduce Motion separately.
3. Repeat offline, on slow Wi‑Fi, and on a first launch after clearing data. Expect visible cached sections on a warm launch. An unavailable section can load or show its existing retry while other sections remain usable.
4. Try a missing or invalid image URL. Check that its original placeholder appears and that the transition continues. Check light and dark themes in Arabic and English.
5. Return from a short and a long background pause on Home, the cart and an order. Verify the same screen, selected address and cart remain. Switch accounts and verify the previous account's address, cart and offers are absent. Use an approved test environment for order and payment flows.
6. In a debug build, capture the sanitized `Startup` log entries for first framework frame, dependency readiness, categories, restaurants, first prepared artwork and splash completion. Use a screen recording or Android tracing to measure the actual first visible image and usable Home frame. The framework trace time alone cannot establish when a pixel was visible.

## Automated checks and changed files

- Targeted startup, cache, splash and Home category run: **49 passed**, exit 0.
- Complete `flutter test --no-pub --concurrency=5 --reporter expanded`: **1,474 passed, 0 failed** in **78 seconds**, exit 0.
- `flutter analyze --no-pub`: **0 errors, 0 warnings, 236 info notices**, exit 1 because of info notices.
- The runs used Flutter 3.44.0 and Dart 3.12.0 and the existing isolated SDK-compatible dependency resolution documented in [the previous readiness report](FINAL_PRODUCTION_READINESS.md). The delivered dependency files were not changed for this revision.
- No Android APK was built and no physical Android or live-service timing was measured for this revision.

- Modified `LOCAL_SETUP.md`
- Added `docs/FAST_STARTUP_VERIFICATION.md`
- Modified `lib/app/app.dart`
- Added `lib/app/startup_home_preparation.dart`
- Modified `lib/core/cache/public_image_cache.dart`
- Modified `lib/core/widgets/app_network_image.dart`
- Modified `lib/features/address/presentation/pages/address_gate.dart`
- Modified `lib/features/home/data/datasources/home_ads_data_source.dart`
- Modified `lib/features/home/presentation/pages/home_page.dart`
- Modified `lib/features/home/presentation/widgets/home_categories.dart`
- Modified `lib/features/home/presentation/widgets/home_offer_tickets.dart`
- Modified `lib/features/shell/presentation/pages/main_shell_page.dart`
- Modified `lib/main.dart`
- Added `test/app/startup_home_preparation_test.dart`
- Modified `test/core/cache/public_image_cache_test.dart`
