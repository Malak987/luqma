import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:luqma_app/core/constants/app_assets.dart';
import 'package:luqma_app/core/di/service_locator.dart';
import 'package:luqma_app/core/notifications/push_notifications_service.dart';
import 'package:luqma_app/core/storage/preferences_storage_service.dart';
import 'package:luqma_app/features/address/domain/entities/address.dart';
import 'package:luqma_app/features/address/domain/entities/address_label.dart';
import 'package:luqma_app/features/address/domain/repositories/address_repository.dart';
import 'package:luqma_app/features/address/domain/repositories/address_snapshot_cache.dart';
import 'package:luqma_app/features/authentication/presentation/cubit/auth_session_cubit.dart';
import 'package:luqma_app/features/cart/domain/repositories/cart_repository.dart';
import 'package:luqma_app/features/catalog/domain/entities/cuisine.dart';
import 'package:luqma_app/features/catalog/domain/entities/store.dart';
import 'package:luqma_app/features/catalog/domain/repositories/store_discovery_repository.dart';
import 'package:luqma_app/features/catalog/domain/repositories/category_snapshot_cache.dart';
import 'package:luqma_app/features/favorites/domain/repositories/favorites_repository.dart';
import 'package:luqma_app/features/home/domain/entities/home_ad_banner.dart';
import 'package:luqma_app/features/home/domain/entities/home_category.dart';
import 'package:luqma_app/features/home/domain/repositories/home_ads_repository.dart';
import 'package:luqma_app/features/home/domain/repositories/main_category_repository.dart';
import 'package:luqma_app/features/home/presentation/cubit/home_cubit.dart';
import 'package:luqma_app/features/home/presentation/pages/home_page.dart';
import 'package:luqma_app/features/offers/domain/store_offer.dart';
import 'package:luqma_app/features/offers/domain/store_offers_repository.dart';
import 'package:luqma_app/features/splash/presentation/pages/splash_page.dart';
import 'package:luqma_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/cart/support/cart_fixtures.dart';
import '../features/favorites/support/favorite_fixtures.dart';
import '../features/home/support/main_category_fixtures.dart';
import '../features/home/support/store_fixtures.dart';

const address = Address(
  id: 'test-address',
  label: AddressLabel.home,
  title: 'Home',
  district: 'D',
  city: 'Sohag',
  details: '',
  latitude: 26.5,
  longitude: 31.6,
  isDefault: true,
);
const restaurant = Store(
  id: 'test-store',
  nameAr: 'مطعم الاختبار',
  nameEn: 'Test restaurant',
  mainCategoryId: mainCategoryId,
  isActive: true,
  latitude: 26.5001,
  longitude: 31.6001,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Addresses addresses;
  late _Discovery discovery;
  late _Ads ads;
  late _Offers offers;
  late FakeCartRepository cartRepo;
  late FakeMainCategoryRepository categories;
  late HomeCubit preparedHome;
  late int homeFactoryCalls;

  Future<void> configure({bool authenticated = true}) async {
    FlutterSecureStorage.setMockInitialValues({
      if (authenticated)
        'auth_session_v1': '{"token":"test-token","userId":"test-user",'
            '"userName":"Test","expiresAt":"2099-01-01T00:00:00Z"}',
    });
    SharedPreferences.setMockInitialValues({
      PreferencesStorageService.hasCompletedOnboardingKey: true,
    });
    addresses = _Addresses();
    discovery = _Discovery()..stores = [restaurant];
    ads = _Ads();
    offers = _Offers();
    cartRepo = FakeCartRepository();
    categories = FakeMainCategoryRepository(categories: [homeCategory()]);
    sl.registerSingleton<AddressRepository>(addresses);
    sl.registerSingleton<StoreDiscoveryRepository>(discovery);
    sl.registerSingleton<HomeAdsRepository>(ads);
    sl.registerSingleton<StoreOffersRepository>(offers);
    sl.registerSingleton<CartRepository>(cartRepo);
    sl.registerSingleton<FavoritesRepository>(FakeFavoritesRepository());
    sl.registerSingleton<MainCategoryRepository>(categories);
    await configureDependencies(
        preferences: await SharedPreferences.getInstance());
    await sl.unregister<PushNotificationsService>();
    sl.registerLazySingleton<PushNotificationsService>(_NoPush.new);
    preparedHome = sl<HomeCubit>();
    await sl.unregister<HomeCubit>();
    homeFactoryCalls = 0;
    sl.registerFactory<HomeCubit>(() {
      homeFactoryCalls++;
      return preparedHome;
    });
  }

  Future<void> firstFrame(WidgetTester tester) async {
    await tester.runAsync(() async {
      await AssetLottie(AppAssets.logoAnimationLight).load();
      await AssetLottie(AppAssets.logoAnimationDark).load();
    });
    await tester.pumpWidget(LuqmaStartup(configure: () async {}));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 32));
    expect(find.byType(SplashPage), findsOneWidget);
  }

  Future<void> finishAnimation(WidgetTester tester) async {
    final animation = tester
        .widget<LottieBuilder>(
          find.byKey(const Key('splash_lottie_animation')),
        )
        .controller as AnimationController;
    expect(animation.duration, const Duration(milliseconds: 4400));
    final remaining = animation.duration! - animation.lastElapsedDuration!;
    await tester.pump(remaining - const Duration(milliseconds: 1));
    expect(find.byType(SplashPage), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2));
    await tester.pump();
    await tester.pump();
    expect(find.byType(SplashPage), findsNothing);
  }

  tearDown(() => sl.reset());

  testWidgets('cached Home is usable on splash handoff with no duplicate reads',
      (tester) async {
    await configure();
    await sl<AddressSnapshotCache>().write([address], address.id);
    await sl<CategorySnapshotCache>().writeMainCategories([homeCategory()]);
    final hung = Completer<List<HomeCategory>>();
    final offlineAddress = Completer<List<Address>>();
    final pendingOffers = Completer<List<StoreOffer>>();
    categories.pendingResult = hung;
    addresses.pending = offlineAddress;
    offers.pending = pendingOffers;

    await firstFrame(tester);
    expect(categories.calls, 1);
    expect(discovery.calls, 1);
    expect(discovery.cuisineCalls, 1);
    expect(addresses.calls, 1);
    expect(ads.calls, 1);
    expect(offers.calls, 1);
    expect(cartRepo.getMyCartCalls, 1);
    expect(find.byType(HomePage), findsNothing);
    await finishAnimation(tester);
    final home = find.byType(HomePage);
    expect(home, findsOneWidget);
    expect(tester.element(home).read<HomeCubit>(), same(preparedHome));
    expect(find.byKey(const ValueKey('category_card_$mainCategoryId')),
        findsOneWidget);
    expect(find.byKey(const Key('home_restaurants_results')), findsOneWidget);
    expect(homeFactoryCalls, 1);
    expect(categories.calls, 1);
    expect(discovery.calls, 1);
    expect(offers.calls, 1);

    offlineAddress.completeError(StateError('offline'));
    hung.completeError(StateError('offline'));
    pendingOffers.completeError(StateError('offline'));
    await tester.pump();
    expect(find.byType(HomePage), findsOneWidget);
    expect(find.byKey(const Key('home_restaurants_results')), findsOneWidget);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(identical(tester.element(home).read<HomeCubit>(), preparedHome),
        isTrue);
    expect(addresses.calls, 1);
    expect(categories.calls, 1);
    expect(discovery.calls, 1);
    expect(cartRepo.getMyCartCalls, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('missing category cache can finish splash while the API hangs',
      (tester) async {
    await configure();
    final hung = Completer<List<HomeCategory>>();
    categories.pendingResult = hung;
    await firstFrame(tester);
    expect(categories.calls, 1);
    await finishAnimation(tester);
    expect(find.byType(HomePage), findsOneWidget);
    expect(find.byKey(const Key('home_categories_loading')), findsOneWidget);
    expect(categories.calls, 1);
    hung.complete([homeCategory()]);
    await tester.pump();
    expect(find.byKey(const ValueKey('category_card_$mainCategoryId')),
        findsOneWidget);
    expect(discovery.calls, 1);
    expect(homeFactoryCalls, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'a two-second cold catalog response completes during the animation',
      (tester) async {
    await configure();
    final response = Completer<List<HomeCategory>>();
    categories.pendingResult = response;
    await firstFrame(tester);
    expect(categories.calls, 1);
    await tester.pump(const Duration(seconds: 2));
    response.complete([homeCategory()]);
    await tester.pump();
    expect(find.byType(SplashPage), findsOneWidget);
    expect(preparedHome.state.restaurants, hasLength(1));
    await finishAnimation(tester);
    expect(find.byType(HomePage), findsOneWidget);
    expect(find.byKey(const Key('home_restaurants_results')), findsOneWidget);
    expect(discovery.calls, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('signed-out startup never prepares protected Home resources',
      (tester) async {
    await configure(authenticated: false);
    await firstFrame(tester);
    await finishAnimation(tester);
    expect(find.byType(HomePage), findsNothing);
    expect(homeFactoryCalls, 0);
    expect(addresses.calls, 0);
    expect(cartRepo.getMyCartCalls, 0);
    expect(offers.calls, 0);
    await tester.pumpWidget(const SizedBox.shrink());
    await preparedHome.close();
  });

  testWidgets('logout during splash retires the preloaded instances',
      (tester) async {
    await configure();
    final hung = Completer<List<HomeCategory>>();
    categories.pendingResult = hung;
    await firstFrame(tester);
    expect(homeFactoryCalls, 1);
    await sl<AuthSessionCubit>().logout();
    await tester.pump();
    expect(preparedHome.isClosed, isTrue);
    hung.complete([homeCategory()]);
    await finishAnimation(tester);
    expect(find.byType(HomePage), findsNothing);
    expect(discovery.calls, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _Addresses implements AddressRepository {
  int calls = 0;
  Completer<List<Address>>? pending;

  @override
  Future<List<Address>> getMyAddresses() async {
    calls++;
    return pending == null ? [address] : await pending!.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Discovery extends FakeStoreDiscoveryRepository {
  int cuisineCalls = 0;

  @override
  Future<List<Cuisine>> getActiveCuisines({String? mainCategoryId}) async {
    cuisineCalls++;
    return const [];
  }
}

class _Ads implements HomeAdsRepository {
  int calls = 0;

  @override
  Future<List<HomeAdBanner>> getActiveAds() async {
    calls++;
    return const [];
  }

  @override
  Future<String?> getAdvertisedItemId(HomeAdBanner ad) async => null;
}

class _Offers implements StoreOffersRepository {
  int calls = 0;
  Completer<List<StoreOffer>>? pending;

  @override
  Future<List<StoreOffer>> list({String? storeId}) async {
    calls++;
    return pending == null ? [] : await pending!.future;
  }

  @override
  Future<StoreOffer> getById(String id) =>
      throw StateError('Unexpected lookup');
}

class _NoPush extends PushNotificationsService {
  _NoPush()
      : super(
            auth: sl(),
            storage: sl(),
            preferences: sl(),
            tokens: sl(),
            router: sl());

  @override
  Future<void> start() async {}
}
