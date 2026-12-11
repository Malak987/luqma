import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/store.dart';
import '../../domain/queries/catalog_identifiers.dart';
import '../../domain/queries/catalog_paging.dart';
import '../../domain/queries/store_filters.dart';
import '../../domain/queries/store_query.dart';
import '../../domain/usecases/get_active_cuisines_use_case.dart';
import '../../domain/usecases/get_stores_use_case.dart';
import 'store_discovery_state.dart';

class StoreDiscoveryCubit extends Cubit<StoreDiscoveryState> {
  StoreDiscoveryCubit({
    required this.mainCategoryId,
    required GetActiveCuisinesUseCase getActiveCuisines,
    required GetStoresUseCase getStores,
    required CatalogPaging paging,
  })  : _getActiveCuisines = getActiveCuisines,
        _getStores = getStores,
        _paging = paging,
        super(StoreDiscoveryState());

  final String mainCategoryId;
  final GetActiveCuisinesUseCase _getActiveCuisines;
  final GetStoresUseCase _getStores;
  final CatalogPaging _paging;
  bool _started = false;
  bool _refreshing = false;
  int _generation = 0;
  StoreOrigin? _origin;
  bool _requireOrigin = false;

  Future<void> setDeliveryOrigin(StoreOrigin? origin) async {
    final valid = origin != null && isValidStoreOrigin(origin) ? origin : null;
    if (isClosed || (_requireOrigin && valid == _origin)) return;
    _requireOrigin = true;
    _origin = valid;
    if (_started) await _reloadStores();
  }
  StoreQuery? _firstPageRequest;
  Future<void>? _cuisineRequest;

  Future<void> load() async {
    if (isClosed || _started) return;
    _started = true;
    if (!isCatalogId(mainCategoryId)) {
      const failure = Failure(FailureCode.validation,
          debugMessage: 'Invalid category context');
      emit(state.copyWith(
        cuisines: CuisineSectionState(
            status: CatalogStatus.failure, failure: failure),
        stores:
            StoreListingState(status: CatalogStatus.failure, failure: failure),
      ));
      return;
    }
    // Each branch handles its own failure. Slow/broken cuisines cannot gate stores.
    await Future.wait<void>([_loadCuisines(), _reloadStores()]);
  }

  Future<void> selectCuisine(String? id) async {
    if (isClosed || _sameId(id, state.selectedCuisineId)) return;
    if (id != null &&
        (!isCatalogId(id) ||
            !state.cuisines.items.any((item) => _sameId(item.id, id)))) return;
    emit(state.copyWith(selectedCuisineId: id, clearCuisine: id == null));
    await _reloadStores();
  }

  Future<void> setOpenNowOnly(bool value) async {
    if (isClosed || value == state.openNowOnly) return;
    emit(state.copyWith(openNowOnly: value));
    await _reloadStores();
  }

  void setSearchQuery(String text) {
    final query = text.trim();
    if (isClosed || query == state.searchQuery) return;
    emit(state.copyWith(searchQuery: query));
  }

  /// Applies the whole filter sheet in one go: one state change and, only if a
  /// listing filter changed, one reload.
  Future<void> applyFilters({
    required String? cuisineId,
    required bool openNowOnly,
    required StorePriceRange? priceRange,
    required StoreSort sort,
    required StoreOrderMode orderMode,
  }) async {
    if (isClosed || priceRange?.isValid == false) return;
    final knownCuisine = cuisineId == null ||
        (isCatalogId(cuisineId) &&
            state.cuisines.items.any((item) => _sameId(item.id, cuisineId)));
    final nextCuisine = knownCuisine ? cuisineId : state.selectedCuisineId;
    final listingChanged = !_sameId(nextCuisine, state.selectedCuisineId) ||
        openNowOnly != state.openNowOnly || priceRange != state.priceRange;
    final next = state.copyWith(
      selectedCuisineId: nextCuisine,
      clearCuisine: nextCuisine == null,
      openNowOnly: openNowOnly,
      priceRange: priceRange,
      clearPriceRange: priceRange == null,
      sort: sort,
      orderMode: orderMode,
    );
    if (!listingChanged) {
      emit(next);
    } else {
      await _reloadStores(stateOverride: next);
      await searchRemainingPages();
    }
  }

  /// Clears every filter and the search text.
  Future<void> clearAllFilters() async {
    if (isClosed) return;
    final hadListingFilters = state.hasServerFilters || state.priceRange != null;
    final hadClientFilters = state.hasActiveFilters ||
        state.orderMode != StoreOrderMode.delivery;
    if (!hadListingFilters && !hadClientFilters && state.searchQuery.isEmpty) {
      return;
    }

    final clearedState = state.copyWith(
      clearCuisine: true,
      openNowOnly: false,
      clearSearch: true,
      clearPriceRange: true,
      sort: StoreSort.recommended,
      orderMode: StoreOrderMode.delivery,
    );
    if (!hadListingFilters) {
      emit(clearedState);
      return;
    }
    await _reloadStores(stateOverride: clearedState);
  }

  /// Explicit search walks the existing paginated API. Typing filters the
  /// pages already on screen and may prefetch a few more. Stop when the
  /// customer changes scope. [maxPages] bounds an automatic prefetch so a
  /// keystroke cannot walk a 10,000-store catalog.
  Future<void> searchRemainingPages({int? maxPages}) =>
      _loadRemainingPages(maxPages: maxPages);

  /// Largest published price on the loaded pages. Opening the budget picker
  /// never fetches the remaining listing or waits on menu requests.
  num? get publishedPriceCeiling {
    num? ceiling;
    for (final store in state.stores.items) {
      if (!store.hasPriceRange) continue;
      final price = store.priceTo!;
      if (ceiling == null || price > ceiling) ceiling = price;
    }
    return ceiling;
  }

  Future<void> _loadRemainingPages({int? maxPages}) async {
    final generation = _generation;
    final query = state.searchQuery;
    if (query.isEmpty) return;
    var loaded = 0;
    while (!isClosed && generation == _generation && query == state.searchQuery) {
      if (maxPages != null && loaded >= maxPages) return;
      final listing = state.stores;
      if (listing.status == CatalogStatus.loading || listing.isLoadingMore) {
        await stream.firstWhere((next) => next.stores != listing ||
            next.searchQuery != query, orElse: () => state);
        continue;
      }
      if (listing.status != CatalogStatus.success || !listing.hasNextPage ||
          listing.nextPageFailure != null || listing.pageNumber == null) return;
      await loadNextPage();
      loaded++;
      if (listing.pageNumber == state.stores.pageNumber) return;
    }
  }

  Future<void> retryCuisines() => _loadCuisines();
  Future<void> retryStores() => _reloadStores();
  Future<void> loadNextPage() => _loadNextPage();
  Future<void> retryNextPage() => _loadNextPage(retry: true);

  Future<void> refresh() async {
    if (isClosed || _refreshing || !isCatalogId(mainCategoryId)) return;
    _refreshing = true;
    final generation = _generation;
    try {
      // If metadata removes a selection, _loadCuisines resets to All and issues
      // exactly one new query. Do not issue another identical page-one request.
      await _loadCuisines();
      if (!isClosed && generation == _generation) await _reloadStores();
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _loadCuisines() {
    if (isClosed || !isCatalogId(mainCategoryId)) return Future<void>.value();
    return _cuisineRequest ??= _fetchCuisines().whenComplete(() {
      _cuisineRequest = null;
    });
  }

  Future<void> _fetchCuisines() async {
    emit(state.copyWith(
        cuisines: CuisineSectionState(
      status: CatalogStatus.loading,
      items: state.cuisines.items,
    )));
    try {
      final cuisines = await _getActiveCuisines(mainCategoryId: mainCategoryId);
      if (isClosed) return;
      final reset = state.selectedCuisineId != null &&
          !cuisines
              .any((cuisine) => _sameId(cuisine.id, state.selectedCuisineId));
      emit(state.copyWith(
        cuisines: CuisineSectionState(
          status:
              cuisines.isEmpty ? CatalogStatus.empty : CatalogStatus.success,
          items: cuisines,
        ),
        clearCuisine: reset,
      ));
      if (reset) await _reloadStores();
    } on FailureException catch (error) {
      _cuisinesFailed(error.failure);
    } catch (_) {
      _cuisinesFailed(const Failure(FailureCode.unknown));
    }
  }

  void _cuisinesFailed(Failure failure) {
    if (isClosed) return;
    emit(state.copyWith(
        cuisines: CuisineSectionState(
      status: CatalogStatus.failure,
      items: state.cuisines.items,
      failure: failure,
    )));
  }

  StoreQuery _query(int page, {StoreDiscoveryState? fromState}) {
    final filters = fromState ?? state;
    return StoreQuery(
      mainCategoryId: mainCategoryId,
      origin: _origin,
      cuisineId: filters.selectedCuisineId,
      openNowOnly: filters.openNowOnly,
      priceRange: filters.priceRange,
      pageNumber: page,
      pageSize: _paging.pageSize,
    );
  }

  Future<void> _reloadStores({StoreDiscoveryState? stateOverride}) async {
    if (isClosed) return;
    final startingState = stateOverride ?? state;
    if (_requireOrigin && _origin == null) {
      _generation++;
      _firstPageRequest = null;
      emit(startingState.copyWith(stores: StoreListingState(status: CatalogStatus.empty)));
      return;
    }
    final query = _query(_paging.firstPage, fromState: startingState);
    if (_firstPageRequest == query &&
        state.stores.status == CatalogStatus.loading) return;
    final generation = ++_generation;
    _firstPageRequest = query;
    emit(startingState.copyWith(
        stores: StoreListingState(status: CatalogStatus.loading)));
    try {
      var page = await _getStores(query);
      while ((query.origin != null || query.priceRange != null) &&
          page.items.isEmpty && page.hasNextPage &&
          !isClosed && generation == _generation) {
        page = await _getStores(_query(page.pageNumber + 1));
      }
      if (isClosed || generation != _generation) return;
      emit(state.copyWith(
          stores: StoreListingState(
        status: page.items.isEmpty && !page.hasNextPage
            ? CatalogStatus.empty
            : CatalogStatus.success,
        items: _deduplicate(page.items),
        pageNumber: page.pageNumber,
        totalPages: page.totalPages,
        totalCount: page.totalCount,
        hasNextPage: page.hasNextPage,
      )));
    } on FailureException catch (error) {
      _storesFailed(error.failure, generation);
    } catch (_) {
      _storesFailed(const Failure(FailureCode.unknown), generation);
    } finally {
      if (generation == _generation) _firstPageRequest = null;
    }
  }

  void _storesFailed(Failure failure, int generation) {
    if (isClosed || generation != _generation) return;
    emit(state.copyWith(
        stores: StoreListingState(
      status: CatalogStatus.failure,
      failure: failure,
    )));
  }

  Future<void> _loadNextPage({bool retry = false}) async {
    if (isClosed) return;
    final current = state.stores;
    if (current.status != CatalogStatus.success ||
        !current.hasNextPage ||
        current.pageNumber == null ||
        current.isLoadingMore ||
        (!retry && current.nextPageFailure != null)) return;
    final generation = _generation;
    final query = _query(current.pageNumber! + 1);
    emit(state.copyWith(stores: current.withPagination(loading: true)));
    try {
      final page = await _getStores(query);
      if (isClosed || generation != _generation) return;
      final items = _deduplicate([...current.items, ...page.items]);
      emit(state.copyWith(
          stores: StoreListingState(
        status: items.isEmpty && !page.hasNextPage
            ? CatalogStatus.empty
            : CatalogStatus.success,
        items: items,
        pageNumber: page.pageNumber,
        totalPages: page.totalPages,
        totalCount: page.totalCount,
        hasNextPage: page.hasNextPage,
      )));
    } on FailureException catch (error) {
      _nextPageFailed(error.failure, generation);
    } catch (_) {
      _nextPageFailed(const Failure(FailureCode.unknown), generation);
    }
  }

  void _nextPageFailed(Failure failure, int generation) {
    if (isClosed || generation != _generation) return;
    emit(state.copyWith(stores: state.stores.withPagination(failure: failure)));
  }

  List<Store> _deduplicate(List<Store> items) => <String, Store>{
        for (final store in items) store.id.toLowerCase(): store
      }.values.toList(growable: false);

  bool _sameId(String? a, String? b) => a?.toLowerCase() == b?.toLowerCase();
}
