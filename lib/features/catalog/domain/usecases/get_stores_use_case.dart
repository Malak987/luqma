import '../../../../core/error/failures.dart';
import '../entities/catalog_page.dart';
import '../entities/store.dart';
import '../queries/catalog_identifiers.dart';
import '../queries/store_query.dart';
import '../repositories/store_discovery_repository.dart';
import '../repositories/store_route_distance.dart';

class GetStoresUseCase {
  const GetStoresUseCase(this._repository, {StoreRouteDistance? routeDistance})
      : _routeDistance = routeDistance;
  final StoreDiscoveryRepository _repository;
  final StoreRouteDistance? _routeDistance;

  static const int maximumDeliveryMeters = 5000;

  Future<CatalogPage<Store>> call(StoreQuery query) async {
    final origin = query.origin;
    if ((origin != null && !isValidStoreOrigin(origin)) || !isCatalogId(query.mainCategoryId) ||
        (query.cuisineId != null && !isCatalogId(query.cuisineId!)) ||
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
    if (origin == null) return page;
    final routes = _routeDistance;
    if (routes == null) {
      throw const FailureException(Failure(FailureCode.network));
    }
    final candidates = <Store, StoreOrigin>{
      for (final store in page.items)
        if (store.hasUsableCoordinates)
          store: (latitude: store.latitude!, longitude: store.longitude!),
    };
    final distances = await routes.measure(
      candidates.values.toSet().toList(growable: false), origin,
    );
    final qualified = <Store>[];
    for (final entry in candidates.entries) {
      final meters = distances[entry.value];
      if (meters != null && meters >= 0 && meters <= maximumDeliveryMeters) {
        qualified.add(entry.key.withDistanceKm(meters / 1000));
      }
    }
    return CatalogPage(
      items: qualified,
      pageNumber: page.pageNumber,
      totalPages: page.totalPages,
      totalCount: page.totalCount,
      hasPreviousPage: page.hasPreviousPage,
      hasNextPage: page.hasNextPage,
    );
  }
}
