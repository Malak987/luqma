import '../queries/menu_item_filters.dart';
import '../queries/menu_item_query.dart';
import 'get_menu_items_use_case.dart';

/// Whether a store currently has at least one discounted menu item.
///
/// The Store API carries no offers flag, so this asks the menu for the first
/// page of sale-only items. Only real compare-at prices count as an offer.
class HasStoreOffersUseCase {
  const HasStoreOffersUseCase(this._getItems);
  final GetMenuItemsUseCase _getItems;

  Future<bool> call(String storeId, {required int firstPage}) async {
    final page = await _getItems(MenuItemQuery(
      storeId: storeId,
      pageNumber: firstPage,
      pageSize: 20,
      filters: const MenuItemFilters(saleOnly: true),
    ));
    return page.items.any((item) => item.hasSale);
  }
}
