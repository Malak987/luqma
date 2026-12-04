import '../../../catalog/domain/queries/menu_item_query.dart';
import '../../../catalog/domain/repositories/store_menu_repository.dart';

/// Uses the catalog's category ownership to resolve older favourite projections.
class ResolveFavoriteStores {
  const ResolveFavoriteStores(this._catalog);
  final StoreMenuRepository _catalog;

  Future<Map<String, String>> call(Set<String> itemIds, bool Function() isCurrent) async {
    final categories = await _catalog.getActiveCategories('');
    if (!isCurrent() || categories.isEmpty) return {};
    final categoryStores = {
      for (final category in categories) category.id.toLowerCase(): category.storeId,
    };
    final resolved = <String, String>{};
    final remaining = {...itemIds};
    for (var number = 1; number <= 200 && remaining.isNotEmpty && isCurrent(); number++) {
      final page = await _catalog.getItems(MenuItemQuery(
        storeId: '', pageNumber: number, pageSize: 20,
      ));
      if (page.pageNumber != number) break;
      for (final product in page.items) {
        final id = product.id.toLowerCase();
        if (!remaining.remove(id)) continue;
        final store = categoryStores[product.menuCategoryId.toLowerCase()];
        if (store != null) resolved[id] = store;
      }
      if (!page.hasNextPage || page.items.isEmpty) break;
    }
    return resolved;
  }
}
