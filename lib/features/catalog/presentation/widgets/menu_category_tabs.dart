import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../cubit/store_menu_cubit.dart';
import '../cubit/store_menu_state.dart';
import '../utils/menu_sections_controller.dart';
import '../utils/offer_category_label.dart';

/// Background of the category bar: the page background, a touch lighter.
Color menuBarColor(AppSemanticColors colors) =>
    Color.alphaBlend(colors.surface.withValues(alpha: .5), colors.background);

/// Pins the category bar under the status bar while the menu scrolls.
///
/// [topInset] is the status bar height: the pinned header grows by it so the
/// bar never sits under the system clock. While the header is not pinned the
/// extra band simply shows the page background.
class MenuCategoryTabsDelegate extends SliverPersistentHeaderDelegate {
  const MenuCategoryTabsDelegate({
    required this.topInset,
    required this.sections,
    required this.onOpenFilters,
    required this.onSelectCategory,
    required this.onSelectAll,
  });

  static const double barHeight = 64;

  final double topInset;
  final MenuSectionsController sections;
  final VoidCallback onOpenFilters;
  final ValueChanged<String> onSelectCategory;
  final VoidCallback onSelectAll;

  @override
  double get minExtent => barHeight + topInset;

  @override
  double get maxExtent => barHeight + topInset;

  @override
  Widget build(
      BuildContext context, double shrinkOffset, bool overlapsContent) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    return ColoredBox(
      key: sections.barKey,
      color: menuBarColor(colors),
      child: Padding(
        padding: EdgeInsets.only(top: topInset),
        child: MenuCategoryTabs(
          sections: sections,
          onOpenFilters: onOpenFilters,
          onSelectCategory: onSelectCategory,
          onSelectAll: onSelectAll,
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant MenuCategoryTabsDelegate oldDelegate) =>
      oldDelegate.topInset != topInset || oldDelegate.sections != sections;
}

/// Filter capsule + "All" + one tab per menu category.
///
/// The burgundy capsule marks the current category. It follows the scroll by
/// itself and moves when the person taps a tab. Categories loading or failing
/// never hide the products below.
class MenuCategoryTabs extends StatelessWidget {
  const MenuCategoryTabs({
    required this.sections,
    required this.onOpenFilters,
    required this.onSelectCategory,
    required this.onSelectAll,
    super.key,
  });

  final MenuSectionsController sections;
  final VoidCallback onOpenFilters;
  final ValueChanged<String> onSelectCategory;
  final VoidCallback onSelectAll;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: menuBarColor(colors),
        // A line above and a line below, so the bar reads as its own band.
        border: Border.symmetric(
            horizontal: BorderSide(color: colors.divider, width: 1.2)),
      ),
      child: SizedBox(
        height: MenuCategoryTabsDelegate.barHeight,
        child: Row(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(start: AppSpacing.md),
              child: MenuFilterCapsule(onPressed: onOpenFilters),
            ),
            Expanded(
              child: BlocSelector<StoreMenuCubit, StoreMenuState,
                  (MenuCategoryState, String?)>(
                selector: (state) =>
                    (state.categories, state.filters.menuCategoryId),
                builder: (context, selection) {
                  final (categories, filteredId) = selection;
                  return ValueListenableBuilder<String?>(
                    valueListenable: sections.active,
                    builder: (context, spyId, _) => _TabsList(
                      categories: categories,
                      // A category filter wins; otherwise follow the scroll.
                      activeId: (filteredId ?? spyId)?.toLowerCase(),
                      onSelectCategory: onSelectCategory,
                      onSelectAll: onSelectAll,
                      onRetry: context.read<StoreMenuCubit>().retryCategories,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Burgundy capsule that opens the product filters. A small dot shows when a
/// filter other than the category is active.
class MenuFilterCapsule extends StatelessWidget {
  const MenuFilterCapsule({required this.onPressed, super.key});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    final label = AppLocalizations.of(context).catalog.productFilters;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        key: const Key('menu_filters_button'),
        color: colors.primary,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            width: 56,
            height: 44,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(Icons.tune_rounded, size: 22, color: colors.onPrimary),
                PositionedDirectional(
                  top: 9,
                  end: 12,
                  child: BlocSelector<StoreMenuCubit, StoreMenuState, bool>(
                    selector: (state) =>
                        state.filters.saleOnly ||
                        state.filters.minPrice != null ||
                        state.filters.maxPrice != null ||
                        (state.filters.search?.isNotEmpty ?? false),
                    builder: (context, active) => active
                        ? DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: colors.accent,
                              border: Border.all(
                                  color: colors.primary, width: 1.5),
                            ),
                            child: const SizedBox.square(dimension: 10),
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TabsList extends StatefulWidget {
  const _TabsList({
    required this.categories,
    required this.activeId,
    required this.onSelectCategory,
    required this.onSelectAll,
    required this.onRetry,
  });

  final MenuCategoryState categories;
  final String? activeId;
  final ValueChanged<String> onSelectCategory;
  final VoidCallback onSelectAll;
  final VoidCallback onRetry;

  @override
  State<_TabsList> createState() => _TabsListState();
}

class _TabsListState extends State<_TabsList> {
  static const String _allKey = '__all__';
  final Map<String, GlobalKey> _pillKeys = <String, GlobalKey>{};

  GlobalKey _keyFor(String id) =>
      _pillKeys.putIfAbsent(id, () => GlobalKey(debugLabel: 'menu_tab_$id'));

  @override
  void didUpdateWidget(covariant _TabsList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeId != widget.activeId) _revealActivePill();
  }

  /// Keeps the capsule in view while the page scrolls through sections.
  void _revealActivePill() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final pillContext = _pillKeys[widget.activeId ?? _allKey]?.currentContext;
      if (pillContext == null) return;
      final media = MediaQuery.of(context);
      final reduceMotion =
          media.disableAnimations || media.accessibleNavigation;
      final tabList = Scrollable.maybeOf(pillContext, axis: Axis.horizontal);
      final pill = pillContext.findRenderObject();
      if (tabList == null || pill == null || !pill.attached) return;
      // The static Scrollable.ensureVisible walks ancestor scrollables.
      // Revealing a pill inside the pinned header must only move its tab strip.
      tabList.position.ensureVisible(
        pill,
        alignment: .5,
        duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    final l10n = AppLocalizations.of(context);
    final copy = l10n.catalog;
    final arabic = l10n.locale.languageCode == 'ar';
    final categories = widget.categories;
    final loading = categories.status == MenuStatus.initial ||
        categories.status == MenuStatus.loading;
    final failed = categories.failure != null;
    // A section without a tab (the offers category) counts as "All".
    final activeId = categories.items.any((c) =>
            c.id.toLowerCase() == widget.activeId &&
            !isOfferCategoryLabel(c.nameAr, c.nameEn))
        ? widget.activeId
        : null;

    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        ListView(
          key: const PageStorageKey('menu_category_tabs'),
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm, vertical: AppSpacing.sm),
          children: [
            _TabPill(
              key: _keyFor(_allKey),
              label: copy.allCategories,
              selected: activeId == null,
              onTap: widget.onSelectAll,
            ),
            for (final category in categories.items)
              if (!isOfferCategoryLabel(category.nameAr, category.nameEn))
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 4),
                  child: _TabPill(
                    key: _keyFor(category.id.toLowerCase()),
                    label: arabic ? category.nameAr : category.nameEn,
                    selected: category.id.toLowerCase() == activeId,
                    onTap: () => widget.onSelectCategory(category.id),
                  ),
                ),
            if (failed)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 4),
                child: _TabPill(
                  key: const Key('menu_categories_retry'),
                  label: copy.retry,
                  icon: Icons.refresh_rounded,
                  selected: false,
                  onTap: widget.onRetry,
                ),
              ),
          ],
        ),
        if (loading)
          LinearProgressIndicator(
            minHeight: 2,
            color: colors.primary,
            backgroundColor: Colors.transparent,
            semanticsLabel: copy.loadingMenuCategories,
          ),
      ],
    );
  }
}

/// One tab. The selected one is the burgundy capsule; it cross-fades between
/// tabs so the capsule seems to travel along the bar.
class _TabPill extends StatelessWidget {
  const _TabPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final duration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 220);
    final foreground = selected ? colors.onPrimary : colors.mutedText;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeOut,
          alignment: Alignment.center,
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          decoration: BoxDecoration(
            color: selected ? colors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: foreground),
              const SizedBox(width: AppSpacing.xxs),
            ],
            AnimatedDefaultTextStyle(
              duration: duration,
              style: theme.textTheme.labelLarge!.copyWith(
                  color: foreground, fontWeight: FontWeight.w700),
              child: Text(label),
            ),
          ]),
        ),
      ),
    );
  }
}
