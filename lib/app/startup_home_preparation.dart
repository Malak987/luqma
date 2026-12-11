import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/cache/public_image_cache.dart';
import '../core/di/service_locator.dart';
import '../core/utils/diagnostic_log.dart';
import '../core/widgets/app_network_image.dart';
import '../features/address/presentation/cubit/address_setup_cubit.dart';
import '../features/authentication/presentation/cubit/auth_session_cubit.dart';
import '../features/authentication/presentation/cubit/auth_session_state.dart';
import '../features/cart/presentation/cubit/cart_cubit.dart';
import '../features/catalog/domain/usecases/get_active_cuisines_use_case.dart';
import '../features/catalog/presentation/utils/delivery_store_origin.dart';
import '../features/home/presentation/cubit/home_ads_cubit.dart';
import '../features/home/presentation/cubit/home_cubit.dart';
import '../features/home/presentation/utils/home_layout.dart';
import '../features/home/presentation/widgets/home_categories.dart';
import '../features/offers/domain/store_offer.dart';
import '../features/offers/domain/store_offers_repository.dart';
import '../features/restaurants/domain/restaurant_category_resolver.dart';

/// Carries the cold-start instances through the existing address gate. It
/// never controls when the splash can finish or when Home may be shown.
class StartupHomePreparation {
  StartupHomePreparation({
    required AuthSessionCubit auth,
    required BuildContext splashContext,
    required Stopwatch elapsed,
  })  : _auth = auth,
        _splashContext = splashContext {
    _authChanges = auth.stream.listen((state) {
      if (state.status != AuthSessionStatus.authenticated) {
        final previous = session;
        session = null;
        if (previous != null) unawaited(previous.dispose());
      } else if (_splashContext case final context?) {
        session ??= StartupHomeSession(context, elapsed);
      }
    });
    if (auth.state.status == AuthSessionStatus.authenticated) {
      session = StartupHomeSession(splashContext, elapsed);
    }
  }

  final AuthSessionCubit _auth;
  late final StreamSubscription<AuthSessionState> _authChanges;
  StartupHomeSession? session;
  BuildContext? _splashContext;

  StartupHomeSession? get activeSession =>
      _auth.state.status == AuthSessionStatus.authenticated ? session : null;

  void finishSplash() {
    _splashContext = null;
    session?.finishSplash();
  }

  void dispose() {
    _splashContext = null;
    unawaited(_authChanges.cancel());
    final previous = session;
    session = null;
    if (previous != null) unawaited(previous.dispose());
  }
}

class StartupHomeSession {
  StartupHomeSession(this._context, this._elapsed) {
    _addressChanges = addresses.stream.listen((_) => _applyAddress());
    _homeChanges = home.stream.listen((_) => _prepareVisibleImages());
    _adsChanges = ads.stream.listen((_) => _prepareVisibleImages());
    unawaited(addresses.load());
    _applyAddress();
    unawaited(home.load());
    unawaited(ads.load());
  }

  final AddressSetupCubit addresses = sl<AddressSetupCubit>();
  final HomeCubit home = sl<HomeCubit>();
  final HomeAdsCubit ads = sl<HomeAdsCubit>();
  CartCubit? cart;
  Future<List<StoreOffer>>? _offersRequest;
  List<StoreOffer>? _offers;

  BuildContext? _context;
  final Stopwatch _elapsed;
  late final StreamSubscription<dynamic> _addressChanges,
      _homeChanges,
      _adsChanges;
  final _requestedImages = <Uri>{};
  bool _duringSplash = true;
  bool _loggedCategories = false,
      _loggedRestaurants = false,
      _loggedImage = false;
  int _preparingImages = 0;
  final _imageQueue = <Future<void> Function()>[];
  String? _cuisinesFor;

  void _applyAddress() {
    final address = addresses.state.selectedAddress;
    home.setDeliveryOrigin(address.storeOrigin);
    if (address == null || !_duringSplash || cart != null) return;

    cart = sl<CartCubit>();
    unawaited(cart!.load());
    if (sl.isRegistered<GetStoreOffersUseCase>()) {
      final request = sl<GetStoreOffersUseCase>()();
      _offersRequest = request;
      unawaited(request.then<void>((offers) {
        if (!addresses.isClosed && identical(_offersRequest, request))
          _offers = offers;
      }, onError: (Object _, StackTrace __) {}));
    }
  }

  ({List<StoreOffer>? value, Future<List<StoreOffer>>? request}) takeOffers() {
    final value = _offers;
    final request = _offersRequest;
    _offers = null;
    _offersRequest = null;
    return (value: value, request: request);
  }

  void _prepareVisibleImages() {
    final context = _context;
    if (context == null || !context.mounted) return;
    final media = MediaQuery.of(context);
    final width = math.min(media.size.width, homeContentMaxWidth) -
        2 * homeHorizontalPadding(media.size.width);
    final categories = HomeCategories.inDisplayOrder(home.state.categories);
    if (categories.isNotEmpty && !_loggedCategories) {
      _loggedCategories = true;
      logDiagnostic(() =>
          'Startup Home categories in ${_elapsed.elapsedMilliseconds} ms');
    }
    if (home.state.restaurants.isNotEmpty && !_loggedRestaurants) {
      _loggedRestaurants = true;
      logDiagnostic(() =>
          'Startup Home restaurants in ${_elapsed.elapsedMilliseconds} ms');
    }
    for (final ad in ads.state.ads.take(1)) {
      _enqueueImage(ad.imageUrl, width);
    }
    for (final category in categories.take(4)) {
      _enqueueImage(category.iconUrl,
          HomeCategories.tileWidth(width, categories.length) - 4,
          categoryArtwork: true);
    }
    for (final store in home.state.restaurants.take(1)) {
      _enqueueImage(store.iconUrl, 50);
      if (store.hasUploadedCover) {
        _enqueueImage(store.coverImageUrl, width, decode: false);
      }
    }
    // Cuisines are used on the Restaurants tab, after the visible Home art.
    final restaurantId = RestaurantCategoryResolver.resolve(categories)?.id;
    if (_cuisinesFor == null &&
        restaurantId != null &&
        sl.isRegistered<GetActiveCuisinesUseCase>()) {
      _cuisinesFor = restaurantId;
      unawaited(sl<GetActiveCuisinesUseCase>()(mainCategoryId: restaurantId)
          .then<void>((cuisines) {
        for (final cuisine in cuisines.take(3)) {
          _enqueueImage(cuisine.imageUrl, 86, categoryArtwork: true);
        }
      }, onError: (Object _, StackTrace __) {}));
    }
  }

  void _enqueueImage(
    String? url,
    double width, {
    bool categoryArtwork = false,
    bool decode = true,
  }) {
    if (kIsWeb || !_duringSplash || _requestedImages.length >= 10) return;
    final uri = publicImageUri(url, allowRelative: categoryArtwork);
    if (uri == null || !_requestedImages.add(uri)) return;
    _imageQueue.add(() async {
      final bytes = await publicImages.prepare(uri);
      final context = _context;
      if (context == null || !decode || bytes == null || !context.mounted)
        return;
      final image = appMemoryArtwork(
          bytes, width, MediaQuery.devicePixelRatioOf(context));
      var failed = false;
      await precacheImage(image, context, onError: (_, __) => failed = true);
      if (!failed && !_loggedImage && _duringSplash) {
        _loggedImage = true;
        logDiagnostic(() =>
            'Startup first visible artwork prepared in ${_elapsed.elapsedMilliseconds} ms');
      }
    });
    _drainImages();
  }

  void _drainImages() {
    while (_duringSplash && _preparingImages < 2 && _imageQueue.isNotEmpty) {
      final task = _imageQueue.removeAt(0);
      _preparingImages++;
      unawaited(task().catchError((Object _) {}).whenComplete(() {
        _preparingImages--;
        _drainImages();
      }));
    }
  }

  void finishSplash() {
    _duringSplash = false;
    _context = null;
    _imageQueue.clear();
    unawaited(_homeChanges.cancel());
    unawaited(_adsChanges.cancel());
  }

  Future<void> dispose() async {
    finishSplash();
    _offers = null;
    _offersRequest = null;
    await Future.wait<void>([
      addresses.close(),
      home.close(),
      ads.close(),
      if (cart case final current?) current.close(),
      _addressChanges.cancel(),
      _homeChanges.cancel(),
      _adsChanges.cancel(),
    ]);
  }
}
