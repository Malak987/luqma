import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/entities/menu_item.dart';
import '../../domain/queries/menu_item_filters.dart';
import '../cubit/store_menu_cubit.dart';
import '../cubit/store_menu_state.dart';
import 'menu_item_card.dart';
import '../../../../core/widgets/app_network_image.dart';

class StoreOffers extends StatelessWidget {
  const StoreOffers({required this.onOpenItem, required this.onViewAll, super.key});
  final ValueChanged<MenuItem> onOpenItem;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<StoreMenuCubit, StoreMenuState, (String, MenuItemFilters, bool)>(
      selector: (state) => (
        state.storeId, state.filters.withCategory(null).withSaleOnly(false),
        state.filters.saleOnly,
      ),
      builder: (context, scope) => scope.$3 ? const SizedBox.shrink() : _OffersContent(
        key: ValueKey(scope),
        storeId: scope.$1,
        filters: scope.$2,
        onOpenItem: onOpenItem,
        onViewAll: onViewAll,
      ),
    );
  }
}

class _OffersContent extends StatefulWidget {
  const _OffersContent({required this.storeId, required this.filters,
    required this.onOpenItem, required this.onViewAll, super.key});
  final String storeId;
  final MenuItemFilters filters;
  final ValueChanged<MenuItem> onOpenItem;
  final VoidCallback onViewAll;

  @override
  State<_OffersContent> createState() => _OffersContentState();
}

class _OffersContentState extends State<_OffersContent> {
  late Future<List<MenuItem>> _offers;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _offers = context.read<StoreMenuCubit>().loadOffers(widget.storeId, widget.filters, () => mounted);
  }

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).catalog;
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    return FutureBuilder<List<MenuItem>>(
      future: _offers,
      builder: (context, snapshot) {
        final items = snapshot.data;
        if (snapshot.connectionState != ConnectionState.done ||
            items == null || items.isEmpty) {
          return const SizedBox.shrink();
        }
        // A tinted band, like the "Offers" strip of a delivery app menu.
        return ColoredBox(
          color: colors.iconSurface.withValues(alpha: .6),
          child: Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text('🔥 ${copy.offers}',
                              style: theme.textTheme.titleMedium?.copyWith(
                                  color: colors.bodyText,
                                  fontWeight: FontWeight.w800)),
                        ),
                      ),
                      TextButton(
                          style: TextButton.styleFrom(foregroundColor: colors.link),
                          onPressed: widget.onViewAll,
                          child: Text(copy.showAll)),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xxs),
                LayoutBuilder(builder: (context, constraints) {
                  final width = (constraints.maxWidth * .41)
                      .clamp(124.0, 172.0).toDouble();
                  final height = items.fold<double>(0, (height, item) =>
                      math.max(height, _OfferTile.layoutHeight(context, item, width)));
                  return SizedBox(
                    height: height,
                    child: ListView.separated(
                      key: const PageStorageKey('store_offers_list'),
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.sm),
                      itemBuilder: (context, index) => _OfferTile(
                        width: width, item: items[index],
                        onTap: () => widget.onOpenItem(items[index]),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Offer card: the photo in a rounded box with a "Save X" badge, then the
/// name and the price with the old price struck through under it.
class _OfferTile extends StatelessWidget {
  const _OfferTile({required this.width, required this.item, required this.onTap});
  final double width;
  final MenuItem item;
  final VoidCallback onTap;

  static double layoutHeight(BuildContext context, MenuItem item, double width) {
    final l = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final fallback = DefaultTextStyle.of(context).style;

    double height(String value, TextStyle? style, {int? maxLines}) {
      final painter = TextPainter(
        text: TextSpan(text: value, style: fallback.merge(style)),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        locale: l.locale,
        maxLines: maxLines,
        ellipsis: maxLines == null ? null : '…',
      )..layout(maxWidth: width);
      final result = painter.height;
      painter.dispose();
      return result;
    }

    final name = l.locale.languageCode == 'ar' ? item.nameAr : item.nameEn;
    final title = height(name, text.bodySmall?.copyWith(fontWeight: FontWeight.w700),
        maxLines: 2);
    final price = height(l.catalog.money(item.price),
        text.titleSmall?.copyWith(fontWeight: FontWeight.w800));
    final oldPrice = item.hasSale
        ? height(l.catalog.money(item.compareAtPrice!), text.bodySmall) + AppSpacing.xxs
        : 0.0;
    return (width + AppSpacing.xs + title + 2 + price + oldPrice + AppSpacing.xs)
        .ceilToDouble();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    final arabic = l.locale.languageCode == 'ar';
    final saving = item.hasSale ? item.compareAtPrice! - item.price : 0;
    return SizedBox(
      width: width,
      child: InkWell(
        borderRadius: AppRadius.largeRadius,
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: AppRadius.largeRadius,
                border: Border.all(color: colors.border),
              ),
              child: ClipRRect(
                borderRadius: AppRadius.largeRadius,
                child: Stack(children: [
                  AspectRatio(
                    aspectRatio: 1,
                    child: AppNetworkImage(
                      url: item.imageUrl,
                      placeholder: const MenuArtworkPlaceholder(),
                    ),
                  ),
                  if (saving > 0)
                    PositionedDirectional(
                      top: AppSpacing.xxs + 2,
                      start: AppSpacing.xxs + 2,
                      end: AppSpacing.xxs + 2,
                      child: Align(
                        alignment: AlignmentDirectional.topStart,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.primary,
                            borderRadius: AppRadius.smallRadius,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            child: Text(
                              l.catalog.save(saving),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.onPrimary,
                                  fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              arabic ? item.nameAr : item.nameEn,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.bodyText, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            MenuItemPrice(item: item, stacked: true),
          ],
        ),
      ),
    );
  }
}
