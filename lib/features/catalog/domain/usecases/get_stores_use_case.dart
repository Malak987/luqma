import 'dart:math' as math;

import '../../../../core/error/failures.dart';
import '../entities/catalog_page.dart';
import '../entities/store.dart';
import '../queries/catalog_identifiers.dart';
import '../queries/catalog_paging.dart';
import '../queries/menu_item_filters.dart';
import '../queries/menu_item_query.dart';
import '../queries/store_filters.dart';
import '../queries/store_query.dart';
import '../repositories/store_discovery_repository.dart';
import '../repositories/store_route_distance.dart';
import 'get_menu_items_use_case.dart';

class GetStoresUseCase {
  const GetStoresUseCase(this._repository, {
    StoreRouteDistance? routeDistance,
    GetMenuItemsUseCase? getMenuItems,
    CatalogPaging menuPaging = const CatalogPaging(),
  }) : _routeDistance = routeDistance,
       _getMenuItems = getMenuItems,
       _menuPaging = menuPaging;
  final StoreDiscoveryRepository _repository;
  final StoreRouteDistance? _routeDistance;
  final GetMenuItemsUseCase? _getMenuItems;
  final CatalogPaging _menuPaging;

  static const int maximumDeliveryMeters = 5000;

  Future<({int distanceMeters, Duration duration})?> deliveryTrip(Store store, StoreOrigin address) async {
    final routes = _routeDistance;
    if (routes is! StoreRouteTiming || !store.isActive ||
        !store.hasUsableCoordinates || !isValidStoreOrigin(address)) return null;
    try {
      return await routes.roadTrip(
        (latitude: store.latitude!, longitude: store.longitude!), address,
      );
    } catch (_) {
      return null;
    }
  }

  Future<int?> deliveryDistance(Store store, StoreOrigin address) async {
    if (!store.isActive || !store.hasUsableCoordinates || !isValidStoreOrigin(address)) return null;
    final origin = (latitude: store.latitude!, longitude: store.longitude!);
    final measured = await _measure([origin], address);
    return measured == null ? _radiusMeters(origin, address).ceil() : measured[origin];
  }

  Future<Map<StoreOrigin, int>?> _measure(List<StoreOrigin> origins, StoreOrigin address) async {
    final routes = _routeDistance;
    if (routes == null || origins.isEmpty) return null;
    try {
      return await routes.measure(origins, address);
    } on FailureException catch (error) {
      if (error.failure is! StoreRouteFailure &&
          error.failure.code != FailureCode.invalidCredentials) rethrow;
      return null;
    }
  }

  Future<CatalogPage<Store>> call(StoreQuery query) async {
    final origin = query.origin;
    if ((origin != null && !isValidStoreOrigin(origin)) || !isCatalogId(query.mainCategoryId) ||
        (query.cuisineId != null && !isCatalogId(query.cuisineId!)) ||
        query.priceRange?.isValid == false ||
        query.pageNumber < 0 ||
        query.pageSize <= 0) {
      throw const FailureException(Failure(
        FailureCode.validation,
        debugMessage: 'Invalid customer store query',
      ));
    }
    final page = await _repository.getStores(query);
    // Validate server scope first. Nearby filtering keeps server page cursors.
    if (page.pageNumber != query.pageNumber ||
        page.items.any((store) =>
        store.mainCategoryId.toLowerCase() !=
            query.mainCategoryId.toLowerCase() ||
            store.isActive != true ||
            (query.openNowOnly && store.isOpenNow != true))) {
      throw const FailureException(Failure(
        FailureCode.unknown,
        debugMessage: 'Store page does not match the requested scope',
      ));
    }
    final range = query.priceRange;
    if (origin == null && range == null) return page;
    final nearby = origin == null ? page.items : await _nearby(page.items, origin);
    final qualified = range == null ? nearby : await _withinBudget(nearby, range);
    return CatalogPage(
      items: qualified,
      pageNumber: page.pageNumber,
      totalPages: page.totalPages,
      totalCount: page.totalCount,
      hasPreviousPage: page.hasPreviousPage,
      hasNextPage: page.hasNextPage,
    );
  }

  Future<List<Store>> _nearby(List<Store> stores, StoreOrigin origin) async {
    final candidates = <Store, StoreOrigin>{
      for (final store in stores)
        if (store.hasUsableCoordinates)
          store: (latitude: store.latitude!, longitude: store.longitude!),
    };
    final roadMeters = await _measure(candidates.values.toSet().toList(), origin);
    final qualified = <Store>[];
    for (final entry in candidates.entries) {
      final meters = roadMeters == null
          ? _radiusMeters(origin, entry.value)
          : roadMeters[entry.value];
      if (meters != null && meters >= 0 && meters <= maximumDeliveryMeters) {
        qualified.add(entry.key.withDistanceKm(meters / 1000));
      }
    }
    return qualified;
  }

  Future<List<Store>> _withinBudget(List<Store> stores, StorePriceRange range) async {
    final qualified = <Store>[];
    const parallelLookups = 4;
    for (var start = 0; start < stores.length; start += parallelLookups) {
      final batch = stores.skip(start).take(parallelLookups);
      final matches = await Future.wait(batch.map((store) async {
        final matches = store.hasPriceRange
            ? store.matchesPriceRange(range.min, range.max)
            : await _menuMatchesBudget(store.id, range);
        return matches ? store : null;
      }));
      qualified.addAll(matches.nonNulls);
    }
    return qualified;
  }

  Future<bool> _menuMatchesBudget(String storeId, StorePriceRange range) async {
    final getMenuItems = _getMenuItems;
    if (getMenuItems == null) return false;
    // The menu endpoint supports inclusive price bounds. Only a matching
    // active item is needed; preserve the original store and page cursors.
    final page = await getMenuItems(MenuItemQuery(
      storeId: storeId,
      pageNumber: _menuPaging.firstPage,
      pageSize: 1,
      filters: MenuItemFilters(minPrice: range.min, maxPrice: range.max),
    ));
    return page.items.any((item) =>
        item.price.isFinite && item.price >= range.min && item.price <= range.max);
  }

  // Haversine great-circle distance. Compare before rounding for display.
  static double _radiusMeters(StoreOrigin a, StoreOrigin b) {
    const radians = math.pi / 180;
    const earthRadiusMeters = 6371008.8;
    final lat = math.sin((b.latitude - a.latitude) * radians / 2);
    final lon = math.sin((b.longitude - a.longitude) * radians / 2);
    final h = lat * lat +
        math.cos(a.latitude * radians) * math.cos(b.latitude * radians) *
            lon * lon;
    return 2 * earthRadiusMeters * math.asin(math.sqrt(h.clamp(0.0, 1.0)));
  }
}
