import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_section_feedback.dart';
import '../../../cart/domain/entities/cart_line.dart';
import '../../../cart/domain/entities/cart_mutation.dart';
import '../../../cart/presentation/cubit/cart_cubit.dart';
import '../../../cart/presentation/cubit/cart_state.dart';
import '../../domain/entities/menu_item.dart';
import '../cubit/store_menu_cubit.dart';
import '../cubit/store_details_cubit.dart';
import '../cubit/store_menu_state.dart';
import '../utils/menu_sections_controller.dart';
import 'menu_item_card.dart';
import '../utils/offer_category_label.dart';
import 'pagination_footer.dart';

class MenuItemResultsSliver extends StatefulWidget {
  const MenuItemResultsSliver({
    required this.onItemTap,
    required this.onAddTap,
    required this.sections,
    this.canOrderWithoutDetails = true,
    super.key,
  });

  /// Gives every category section a key, so the pinned bar can follow the
  /// scroll and jump to a section.
  final MenuSectionsController sections;

  /// Opens the product sheet.
  final ValueChanged<MenuItem> onItemTap;

  /// Quick "Add" on a row: adds directly, or opens the sheet when the product
  /// has options or addons to choose from.
  final ValueChanged<MenuItem> onAddTap;
  final bool canOrderWithoutDetails;
  @override
  State<MenuItemResultsSliver> createState() => _MenuItemResultsSliverState();
}

class _MenuItemResultsSliverState extends State<MenuItemResultsSliver> {
  // Keep lazy child widget identities when appending, not just their keys.
  // Each live tile selects only its own indexed entity. Unchanged cards do not
  // rebuild for footer changes, metadata updates or another product's update.
  final Map<String, Widget> _tiles = {};
  void _openItem(MenuItem item) => widget.onItemTap(item);
  void _addItem(MenuItem item) => widget.onAddTap(item);

  @override
  void didUpdateWidget(covariant MenuItemResultsSliver oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.canOrderWithoutDetails != widget.canOrderWithoutDetails) {
      _tiles.clear();
    }
  }

  @override
  Widget build(
    BuildContext context,
  ) =>
      BlocBuilder<StoreMenuCubit, StoreMenuState>(
        buildWhen: (before, after) =>
            before.products.status != after.products.status ||
            !identical(before.products.items, after.products.items) ||
            before.products.failure != after.products.failure ||
            before.categories != after.categories ||
            before.filters.menuCategoryId != after.filters.menuCategoryId,
        builder: (context, state) {
          final products = state.products;
          final copy = AppLocalizations.of(context).catalog;
          final colors = Theme.of(context).extension<AppSemanticColors>() ??
              AppSemanticColors.light;
          _tiles.removeWhere((id, _) => !products.byId.containsKey(id));
          final loading = products.status == MenuStatus.loading ||
              products.status == MenuStatus.initial;
          if (loading ||
              products.status == MenuStatus.empty ||
              products.status == MenuStatus.failure) {
            return SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              sliver: SliverToBoxAdapter(
                child: AppSectionFeedback(
                  key: Key(
                    loading
                        ? 'menu_products_loading'
                        : products.status == MenuStatus.failure
                            ? 'menu_products_error'
                            : 'menu_products_empty',
                  ),
                  icon: products.status == MenuStatus.failure
                      ? Icons.cloud_off_outlined
                      : Icons.restaurant_menu,
                  loading: loading,
                  message: loading
                      ? copy.loadingProducts
                      : products.status == MenuStatus.failure
                          ? copy.productsFailed
                          : copy.productsEmpty,
                  action: products.status == MenuStatus.failure
                      ? TextButton(
                          key: const Key('menu_products_retry'),
                          style: TextButton.styleFrom(
                              foregroundColor: colors.link),
                          onPressed:
                              context.read<StoreMenuCubit>().retryProducts,
                          child: Text(copy.retry),
                        )
                      : null,
                ),
              ),
            );
          }
          // Each product is its own lazy child. Appending a page preserves the
          // keys and layout offsets of existing rows, even within one category.
          final items = products.items;
          final showHeaders = state.filters.menuCategoryId == null;
          final categories = {
            for (final category in state.categories.items)
              category.id.toLowerCase(): category
          };
          final indices = <String, int>{
            for (final (index, item) in items.indexed)
              item.id.toLowerCase(): index,
          };
          final theme = Theme.of(context);
          final arabic =
              AppLocalizations.of(context).locale.languageCode == 'ar';
          return SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final item = items[index];
                  final id = item.id.toLowerCase();
                  final category = item.menuCategoryId.toLowerCase();
                  final startsSection = index == 0 ||
                      items[index - 1].menuCategoryId.toLowerCase() != category;
                  final nameAr =
                      categories[category]?.nameAr ?? item.menuCategoryNameAr;
                  final nameEn =
                      categories[category]?.nameEn ?? item.menuCategoryNameEn;
                  final showHeader =
                      showHeaders && !isOfferCategoryLabel(nameAr, nameEn);
                  return Column(
                    key: ValueKey(id),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      MenuSectionAnchor(
                        key: ValueKey('menu_section_$category/$id'),
                        sections: widget.sections,
                        categoryId: category,
                        sectionStart: startsSection,
                        child: !startsSection
                            ? Divider(height: 1, color: colors.divider)
                            : showHeader
                                ? Padding(
                                    padding: const EdgeInsets.only(
                                        top: AppSpacing.lg,
                                        bottom: AppSpacing.xs),
                                    child: Semantics(
                                      header: true,
                                      child: Text(
                                        arabic ? nameAr : nameEn,
                                        style: theme.textTheme.headlineSmall
                                            ?.copyWith(
                                                color: colors.bodyText,
                                                fontWeight: FontWeight.w800),
                                      ),
                                    ),
                                  )
                                : const SizedBox(height: AppSpacing.xs),
                      ),
                      _tileFor(id),
                    ],
                  );
                },
                childCount: items.length,
                findChildIndexCallback: (key) =>
                    key is ValueKey<String> ? indices[key.value] : null,
              ),
            ),
          );
        },
      );

  Widget _tileFor(String id) => _tiles.putIfAbsent(
        id,
        () => KeyedSubtree(
          key: ValueKey('menu_item_$id'),
          child: _MenuItemTile(
            itemId: id,
            onTap: _openItem,
            onAdd: _addItem,
            canOrderWithoutDetails: widget.canOrderWithoutDetails,
          ),
        ),
      );
}

class _MenuItemTile extends StatelessWidget {
  const _MenuItemTile({
    required this.itemId,
    required this.onTap,
    required this.onAdd,
    required this.canOrderWithoutDetails,
  });
  final String itemId;
  final ValueChanged<MenuItem> onTap;
  final ValueChanged<MenuItem> onAdd;
  final bool canOrderWithoutDetails;

  @override
  Widget build(
    BuildContext context,
  ) =>
      BlocSelector<StoreMenuCubit, StoreMenuState, MenuItem?>(
        selector: (state) => state.products.byId[itemId],
        builder: (context, item) {
          if (item == null) return const SizedBox.shrink();
          // Configurable products can have several server cart lines. For a
          // plain item, show an in-row stepper only when the response has one
          // unambiguous no-option/no-addon line; no client line key is made.
          final canOrder = context.select((StoreDetailsCubit? details) =>
              details == null
                  ? canOrderWithoutDetails
                  : !details.state.failed && details.state.store.canAcceptOrders);
          final customizable =
              item.options.isNotEmpty || item.addons.isNotEmpty;
          // Only this item's own line is selected, so a change to any other cart
          // line (or the cart total) never rebuilds this card, and a pending
          // request on another item never disables its buttons.
          return BlocSelector<CartCubit, CartState, (CartLine?, bool)>(
            selector: (cart) {
              if (customizable) return (null, false);
              CartLine? match;
              for (final line in cart.items) {
                if (line.menuItemId.toLowerCase() == item.id.toLowerCase() &&
                    line.menuItemOptionId == null &&
                    line.addons.isEmpty) {
                  if (match != null)
                    return (null, false); // ambiguous: keep the add button
                  match = line;
                }
              }
              final pending = cart.mutatingLineKeys.contains(
                cartMutationKey(item.id, null, const <String>[]),
              );
              return (match, pending);
            },
            builder: (context, selection) {
              final line = selection.$1;
              final canUpdate =
                  line != null && !line.isRemoved && line.isAvailable;
              return MenuItemCard(
                item: item,
                quantity: line?.quantity ?? 0,
                isAdding: selection.$2 && line == null,
                readOnlyLine: line != null && !canUpdate,
                onTap: () => onTap(item),
                onAdd: canOrder && item.isActive ? () => onAdd(item) : null,
                onIncrement: canOrder &&
                        canUpdate &&
                        line.quantity < kMaxCartLineQuantity
                    ? () => _changeQuantity(context, line, 1)
                    : null,
                // UpdateToCart(quantity: 0) is the confirmed way to remove this
                // exact plain-cart configuration, so decrement remains available
                // at one. The Cubit retains the line's option/add-on identity.
                onDecrement:
                    canUpdate ? () => _changeQuantity(context, line, -1) : null,
              );
            },
          );
        },
      );

  Future<void> _changeQuantity(
    BuildContext context,
    CartLine line,
    int delta,
  ) async {
    // A delta accumulates from the latest requested quantity, so two quick
    // taps in the same frame never repeat a stale target. The new quantity is
    // already visible; only a failure needs a message.
    final result = await context.read<CartCubit>().changeLineQuantityBy(
          line,
          delta,
        );
    if (!context.mounted || result != CartMutationResult.failed) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).cart.actionFailed),
        ),
      );
  }
}

class MenuItemPaginationSliver extends StatelessWidget {
  const MenuItemPaginationSliver({super.key});
  @override
  Widget build(BuildContext context) =>
      BlocSelector<StoreMenuCubit, StoreMenuState, (bool, bool, bool)>(
        selector: (state) => (
          state.products.loadingMore,
          state.products.nextPageFailure != null,
          state.products.status == MenuStatus.success &&
              state.products.hasNextPage,
        ),
        builder: (context, footer) {
          final copy = AppLocalizations.of(context).catalog;
          return SliverToBoxAdapter(
            child: PaginationFooter(
              key: const Key('menu_products_pagination'),
              loading: footer.$1,
              failed: footer.$2,
              canLoadMore: footer.$3,
              failureLabel: copy.productPaginationFailed,
              loadMoreLabel: copy.loadMoreProducts,
              onRetry: context.read<StoreMenuCubit>().retryNextPage,
              onLoadMore: context.read<StoreMenuCubit>().loadNextPage,
            ),
          );
        },
      );
}
