import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/menu_item.dart';
import '../../domain/entities/catalog_page.dart';
import '../../domain/repositories/category_snapshot_cache.dart';
import '../../domain/queries/catalog_identifiers.dart';
import '../../domain/queries/catalog_paging.dart';
import '../../domain/queries/menu_item_filters.dart';
import '../../domain/queries/menu_item_query.dart';
import '../../domain/usecases/get_active_menu_categories_use_case.dart';
import '../../domain/usecases/get_menu_items_use_case.dart';
import 'store_menu_state.dart';

class StoreMenuCubit extends Cubit<StoreMenuState> {
  StoreMenuCubit(
      {required String storeId,
      required GetActiveMenuCategoriesUseCase getCategories,
      required GetMenuItemsUseCase getItems,
      required CatalogPaging paging,
      CategorySnapshotCache? categoryCache})
      : _getCategories = getCategories,
        _getItems = getItems,
        _paging = paging,
        _categoryCache = categoryCache,
        super(StoreMenuState(storeId: storeId));
  final GetActiveMenuCategoriesUseCase _getCategories;
  final GetMenuItemsUseCase _getItems;
  final CatalogPaging _paging;
  final CategorySnapshotCache? _categoryCache;
  bool _started = false;
  int _categoryGeneration = 0;
  int _productGeneration = 0;
  Future<void>? _categoryRequest;
  MenuItemQuery? _initialRequest;

  Future<void> load() async {
    if (isClosed || _started) return;
    _started = true;
    if (!isCatalogId(state.storeId)) {
      const error = Failure(FailureCode.validation,
          debugMessage: 'Invalid menu store context');
      emit(state.copyWith(
          categories:
              MenuCategoryState(status: MenuStatus.failure, failure: error),
          products: MenuItemListingState(
              status: MenuStatus.failure, failure: error)));
      return;
    }
    final memory = _getCategories.snapshot(state.storeId);
    final cached =
        memory?.value ?? _categoryCache?.readMenuCategories(state.storeId);
    if (cached != null) {
      emit(state.copyWith(
          categories: MenuCategoryState(
              status: cached.isEmpty ? MenuStatus.empty : MenuStatus.success,
              items: cached,
              stale: memory?.fresh != true)));
    }
    await Future.wait<void>([_loadCategories(), _reloadProducts()]);
  }

  /// Routes normally create a fresh Cubit. Also safe if a host changes its
  /// Store snapshot in place, including A -> B -> A with requests in flight.
  Future<void> changeStore(String storeId) async {
    if (isClosed || storeId.toLowerCase() == state.storeId.toLowerCase())
      return;
    _categoryGeneration++;
    _productGeneration++;
    _categoryRequest = null;
    _initialRequest = null;
    _started = false;
    emit(StoreMenuState(storeId: storeId));
    await load();
  }

  Future<void> selectCategory(String? id) async {
    if (isClosed ||
        id?.toLowerCase() == state.filters.menuCategoryId?.toLowerCase())
      return;
    if (id != null &&
        (!isCatalogId(id) ||
            !state.categories.items.any(
                (category) => category.id.toLowerCase() == id.toLowerCase())))
      return;
    await _changeFilters(state.filters.withCategory(id));
  }

  Future<void> search(String text) {
    final trimmed = text.trim();
    return _changeFilters(
        state.filters.withSearch(trimmed.isEmpty ? null : trimmed));
  }

  Future<void> setPriceRange(num? minimum, num? maximum) =>
      _changeFilters(state.filters.withPriceRange(minimum, maximum));
  Future<void> setSaleOnly(bool value) =>
      _changeFilters(state.filters.withSaleOnly(value));
  Future<num?> loadMenuPriceCeiling(bool Function() isCurrent) async {
    final storeId = state.storeId;
    var pageNumber = _paging.firstPage;
    num? maximum;
    while (!isClosed && state.storeId == storeId && isCurrent()) {
      final page = await _getItems(MenuItemQuery(
        storeId: storeId,
        pageNumber: pageNumber,
        pageSize: _paging.pageSize,
      ));
      for (final item in page.items) {
        final price = item.price;
        if (price.isFinite && price >= 0 && (maximum == null || price > maximum)) {
          maximum = price;
        }
      }
      if (!page.hasNextPage) return maximum;
      pageNumber++;
    }
    return null;
  }

  Future<List<MenuItem>> loadOffers(
    String storeId,
    MenuItemFilters filters,
    bool Function() isCurrent,
  ) async {
    final offers = <MenuItem>[];
    var pageNumber = _paging.firstPage;
    while (!isClosed && state.storeId == storeId && isCurrent()) {
      final page = await _getItems(MenuItemQuery(
        storeId: storeId,
        pageNumber: pageNumber,
        pageSize: _paging.pageSize,
        filters: filters.withCategory(null).withSaleOnly(true),
      ));
      offers.addAll(page.items.where((item) => item.hasSale));
      if (!page.hasNextPage || page.pageNumber != pageNumber) {
        return _deduplicate(offers);
      }
      pageNumber++;
    }
    return const [];
  }

  Future<void> selectAllProducts() =>
      _changeFilters(state.filters.withCategory(null).withSaleOnly(false));

  Future<void> showOffers() => _changeFilters(
      state.filters.withCategory(null).withSaleOnly(true));

  Future<void> retryCategories() => _loadCategories();
  Future<void> refreshCategoriesSilently() => _loadCategories();
  Future<void> retryProducts() => _reloadProducts();
  Future<void> loadNextPage() => _loadNextPage();
  Future<void> retryNextPage() => _loadNextPage(retry: true);

  Future<void> _changeFilters(MenuItemFilters filters) async {
    if (isClosed || filters == state.filters || !filters.hasValidPrices) return;
    await _reloadProducts(filters: filters);
  }

  Future<void> _loadCategories() {
    if (isClosed || !isCatalogId(state.storeId)) return Future<void>.value();
    if (_categoryRequest != null) return _categoryRequest!;
    final generation = ++_categoryGeneration;
    final storeId = state.storeId;
    return _categoryRequest =
        _fetchCategories(storeId, generation).whenComplete(() {
      if (generation == _categoryGeneration) _categoryRequest = null;
    });
  }

  Future<void> _fetchCategories(String storeId, int generation) async {
    final hasSnapshot = state.categories.status == MenuStatus.success ||
        state.categories.status == MenuStatus.empty;
    final memory = _getCategories.snapshot(storeId);
    if (!hasSnapshot) {
      emit(state.copyWith(
          categories: MenuCategoryState(
              status: MenuStatus.loading, items: state.categories.items)));
    } else if (memory?.fresh == false) {
      emit(state.copyWith(
          categories: MenuCategoryState(
              status: state.categories.status,
              items: state.categories.items,
              stale: true)));
    }
    try {
      // The memory repository stores normalized, store-scoped categories.
      final cached = memory?.fresh == true ? memory!.value : null;
      final categories = cached ?? await _getCategories(storeId);
      if (!_currentCategoryRequest(storeId, generation)) return;
      final selected = state.filters.menuCategoryId;
      final removed = selected != null &&
          !categories.any((category) =>
              category.id.toLowerCase() == selected.toLowerCase());
      emit(state.copyWith(
          categories: MenuCategoryState(
              status:
                  categories.isEmpty ? MenuStatus.empty : MenuStatus.success,
              items: categories)));
      if (cached == null) {
        try {
          await _categoryCache?.writeMenuCategories(storeId, categories);
        } catch (_) {}
      }
      if (!_currentCategoryRequest(storeId, generation)) return;
      if (removed && state.filters.menuCategoryId == selected)
        await _reloadProducts(filters: state.filters.withCategory(null));
    } on FailureException catch (error) {
      _categoriesFailed(storeId, generation, error.failure);
    } catch (_) {
      _categoriesFailed(
          storeId, generation, const Failure(FailureCode.unknown));
    }
  }

  bool _currentCategoryRequest(String storeId, int generation) =>
      !isClosed &&
      generation == _categoryGeneration &&
      storeId == state.storeId;

  void _categoriesFailed(String storeId, int generation, Failure failure) {
    if (!_currentCategoryRequest(storeId, generation)) return;
    emit(state.copyWith(
        categories: MenuCategoryState(
            status: state.categories.status == MenuStatus.success ||
                    state.categories.status == MenuStatus.empty
                ? state.categories.status
                : MenuStatus.failure,
            items: state.categories.items,
            failure: failure,
            stale: state.categories.stale)));
  }

  MenuItemQuery _query(int page) => MenuItemQuery(
      storeId: state.storeId,
      filters: state.filters,
      pageNumber: page,
      pageSize: _paging.pageSize);

  Future<void> _reloadProducts({MenuItemFilters? filters}) async {
    if (isClosed) return;
    final query = MenuItemQuery(
        storeId: state.storeId,
        filters: filters ?? state.filters,
        pageNumber: _paging.firstPage,
        pageSize: _paging.pageSize);
    if (_initialRequest == query)
      return;
    final generation = ++_productGeneration;
    _initialRequest = query;
    final snapshot = _getItems.snapshot(query);
    // Never reuse a listing from a different filter or restaurant.
    final sameQuery = query.filters == state.filters &&
        (state.products.status == MenuStatus.success ||
            state.products.status == MenuStatus.empty);
    final old = sameQuery
        ? state.products.forRefresh(
            stale: snapshot?.fresh == false || state.products.stale)
        : snapshot == null
            ? null
            : _listing(
                snapshot.value,
                filters: query.filters,
                stale: !snapshot.fresh,
              );
    if (!sameQuery && snapshot?.fresh == true) {
      _initialRequest = null;
      emit(state.copyWith(filters: query.filters, products: old!));
      return;
    }
    emit(state.copyWith(
        filters: query.filters,
        products: old ?? MenuItemListingState(status: MenuStatus.loading)));
    try {
      final page = await _getItems(query);
      if (isClosed || generation != _productGeneration) return;
      _initialRequest = null;
      emit(state.copyWith(
        products: _listing(page, filters: query.filters),
      ));
    } on FailureException catch (error) {
      _productsFailed(generation, error.failure);
    } catch (_) {
      _productsFailed(generation, const Failure(FailureCode.unknown));
    } finally {
      if (generation == _productGeneration) _initialRequest = null;
    }
  }

  void _productsFailed(int generation, Failure failure) {
    if (isClosed || generation != _productGeneration) return;
    final current = state.products;
    if (current.status == MenuStatus.success ||
        current.status == MenuStatus.empty) {
      emit(state.copyWith(
          products: MenuItemListingState(
              status: current.status,
              items: current.items,
              pageNumber: current.pageNumber,
              totalPages: current.totalPages,
              totalCount: current.totalCount,
              hasPreviousPage: current.hasPreviousPage,
              hasNextPage: current.hasNextPage,
              failure: failure,
              stale: true)));
    } else {
      emit(state.copyWith(
          products: MenuItemListingState(
              status: MenuStatus.failure, failure: failure)));
    }
  }

  MenuItemListingState _listing(
    CatalogPage<MenuItem> page, {
    required MenuItemFilters filters,
    bool stale = false,
  }) {
    final items = _orderedPage(_deduplicate(page.items), filters);
    return MenuItemListingState(
        status: items.isEmpty && !page.hasNextPage
            ? MenuStatus.empty
            : MenuStatus.success,
        items: items,
        pageNumber: page.pageNumber,
        totalPages: page.totalPages,
        totalCount: page.totalCount,
        hasPreviousPage: page.hasPreviousPage,
        hasNextPage: page.hasNextPage,
        stale: stale);
  }

  Future<void> _loadNextPage({bool retry = false}) async {
    if (isClosed || _initialRequest != null) return;
    final current = state.products;
    if (current.status != MenuStatus.success ||
        !current.hasNextPage ||
        current.pageNumber == null ||
        current.loadingMore ||
        (!retry && current.nextPageFailure != null)) return;
    final generation = _productGeneration;
    final query = _query(current.pageNumber! + 1);
    emit(state.copyWith(products: current.withPagination(loading: true)));
    try {
      final page = await _getItems(query);
      if (isClosed || generation != _productGeneration) return;
      final itemsById = <String, MenuItem>{...current.byId};
      for (final item in _orderedPage(page.items, query.filters)) {
        // An overlapping page must not change a row already above the footer.
        itemsById.putIfAbsent(item.id.toLowerCase(), () => item);
      }
      final items = itemsById.values.toList(growable: false);
      emit(state.copyWith(
          products: MenuItemListingState(
              status: items.isEmpty && !page.hasNextPage
                  ? MenuStatus.empty
                  : MenuStatus.success,
              items: items,
              pageNumber: page.pageNumber,
              totalPages: page.totalPages,
              totalCount: page.totalCount,
              hasPreviousPage: page.hasPreviousPage,
              hasNextPage: page.hasNextPage,
              failure: current.failure,
              stale: current.stale)));
    } on FailureException catch (error) {
      _nextFailed(generation, error.failure);
    } catch (_) {
      _nextFailed(generation, const Failure(FailureCode.unknown));
    }
  }

  void _nextFailed(int generation, Failure failure) {
    if (isClosed || generation != _productGeneration) return;
    emit(state.copyWith(
        products: state.products.withPagination(error: failure)));
  }

  List<MenuItem> _orderedPage(List<MenuItem> items, MenuItemFilters filters) {
    if (filters.menuCategoryId != null || state.categories.items.isEmpty) {
      return items;
    }
    final ranks = {
      for (final category in state.categories.items)
        category.id.toLowerCase(): category.displayOrder,
    };
    final indexed = items.indexed.toList();
    indexed.sort((a, b) {
      final rankA = ranks[a.$2.menuCategoryId.toLowerCase()] ?? 0x7fffffff;
      final rankB = ranks[b.$2.menuCategoryId.toLowerCase()] ?? 0x7fffffff;
      final order = rankA.compareTo(rankB);
      return order != 0 ? order : a.$1.compareTo(b.$1);
    });
    return indexed.map((entry) => entry.$2).toList(growable: false);
  }

  List<MenuItem> _deduplicate(List<MenuItem> items) => <String, MenuItem>{
        for (final item in items) item.id.toLowerCase(): item,
      }.values.toList(growable: false);
}
