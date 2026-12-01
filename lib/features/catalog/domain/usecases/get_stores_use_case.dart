import '../../../../core/error/failures.dart';
import '../entities/catalog_page.dart';
import '../entities/store.dart';
import '../queries/catalog_identifiers.dart';
import '../queries/store_query.dart';
import '../repositories/store_discovery_repository.dart';

class GetStoresUseCase {
  const GetStoresUseCase(this._repository);
  final StoreDiscoveryRepository _repository;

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
    return CatalogPage(
      items: page.items.where((store) {
        final distance = store.distanceKm;
        return distance != null && distance.isFinite && distance >= 0 && distance <= 5;
      }).toList(growable: false),
      pageNumber: page.pageNumber,
      totalPages: page.totalPages,
      totalCount: page.totalCount,
      hasPreviousPage: page.hasPreviousPage,
      hasNextPage: page.hasNextPage,
    );
  }
}
