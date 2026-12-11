
import 'package:flutter/material.dart';

import '../../../../core/extensions/locale_extensions.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../domain/entities/home_category.dart';
import '../cubit/home_state.dart';
import 'home_section.dart';

/// Premium category cards backed by the loaded category snapshot.
///
/// Three larger cards are visible, with the next card slightly peeking in.
/// Each card is taller than it is wide to give the artwork more room.
class HomeCategories extends StatelessWidget {
  const HomeCategories({
    required this.categories,
    this.status = HomeCategoriesStatus.success,
    this.onRetry,
    this.onCategoryTap,
    this.onSeeAll,
    super.key,
  });

  final List<HomeCategory> categories;
  final HomeCategoriesStatus status;
  final VoidCallback? onRetry;
  final ValueChanged<HomeCategory>? onCategoryTap;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context).home;

    return HomeSection(
      title: l10n.categoriesTitle,
      subtitle: l10n.categoriesSubtitle,
      seeAllLabel: l10n.seeAll,
      onSeeAll: onSeeAll,
      child: _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    final l10n = AppLocalizations.of(context).home;

    switch (status) {
      case HomeCategoriesStatus.initial:
      case HomeCategoriesStatus.loading:
        return Card(
          key: const Key('home_categories_loading'),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Center(
              child: CircularProgressIndicator(
                color: Theme.of(context).colorScheme.primary,
                semanticsLabel: l10n.categoriesLoading,
              ),
            ),
          ),
        );

      case HomeCategoriesStatus.error:
        return HomeSectionPlaceholder(
          key: const Key('home_categories_error'),
          icon: Icons.error_outline,
          message: l10n.categoriesLoadFailed,
          action: SizedBox(
            width: 220,
            child: AppButton(
              key: const Key('home_categories_retry'),
              text: l10n.retry,
              onPressed: onRetry,
            ),
          ),
        );

      case HomeCategoriesStatus.empty:
      case HomeCategoriesStatus.success:
        if (categories.isEmpty) {
          return HomeSectionPlaceholder(
            key: const Key('home_categories_empty'),
            icon: Icons.category_outlined,
            message: l10n.categoriesEmpty,
          );
        }

        final ordered = _ordered(categories);

        return LayoutBuilder(
          key: const Key('home_categories_grid'),
          builder: (context, constraints) {
            const visibleCount = 3;
            const peek = 0.35;
            const gap = AppSpacing.sm;

            final overflowing = ordered.length > visibleCount;

            // Three cards are visible instead of four.
            // This makes every card and its artwork noticeably larger.
            final shownCount = overflowing
                ? visibleCount + peek
                : ordered.length.toDouble();

            final gapsCount = shownCount.ceil() - 1;

            final tileWidth = (constraints.maxWidth -
                gap * gapsCount) /
                shownCount;

            // A slightly taller card gives the illustration more vertical
            // room without scaling or cropping the original artwork.
            final labelHeight = _CategoryItem.labelHeight(context);
            final cardHeight = tileWidth * .92 + labelHeight + 5;

            if (!overflowing) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  for (var i = 0; i < ordered.length; i++) ...<Widget>[
                    if (i > 0) const SizedBox(width: gap),
                    SizedBox(
                      width: tileWidth,
                      height: cardHeight,
                      child: _item(ordered[i], tileWidth),
                    ),
                  ],
                ],
              );
            }

            return SizedBox(
              height: cardHeight,
              child: ListView.separated(
                key: const PageStorageKey('home_categories_rail'),
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                itemCount: ordered.length,
                separatorBuilder: (_, __) =>
                const SizedBox(width: gap),
                itemBuilder: (context, index) {
                  return SizedBox(
                    width: tileWidth,
                    height: cardHeight,
                    child: _item(ordered[index], tileWidth),
                  );
                },
              ),
            );
          },
        );
    }
  }

  Widget _item(HomeCategory category, double size) {
    return _CategoryItem(
      category: category,
      size: size,
      onTap: onCategoryTap == null
          ? null
          : () => onCategoryTap!(category),
    );
  }

  static List<HomeCategory> _ordered(List<HomeCategory> input) {
    final indexed = input.indexed.toList()
      ..sort((a, b) {
        final order = a.$2.displayOrder.compareTo(b.$2.displayOrder);
        return order == 0 ? a.$1.compareTo(b.$1) : order;
      });
    return indexed.map((entry) => entry.$2).toList(growable: false);
  }
}

class _CategoryItem extends StatelessWidget {
  const _CategoryItem({
    required this.category,
    required this.size,
    this.onTap,
  });

  final HomeCategory category;
  final double size;
  final VoidCallback? onTap;

  static const double _radius = 24;

  static double labelHeight(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(11.5) * 1.25 + 6;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;

    final locale = AppLocalizations.of(context).locale;
    final name = locale.isArabic ? category.nameAr : category.nameEn;

    return Semantics(
      key: ValueKey<String>('category_card_${category.id}'),
      button: onTap != null,
      label: name,
      excludeSemantics: true,
      child: Material(
        color: colors.iconSurface,
        borderRadius: BorderRadius.circular(_radius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(_radius),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(2, 2, 2, 3),
            child: Column(
              children: [
                // Artwork gets almost all available card height.
                Expanded(
                  child: SizedBox(
                    width: double.infinity,
                    child: _CategoryArtwork(
                      category: category,
                      size: size,
                    ),
                  ),
                ),

                // No separate label background or divider.
                SizedBox(
                  height: labelHeight(context),
                  width: double.infinity,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.bodyText,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          height: 1.1,
                        ),
                      ),
                    ),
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

class _CategoryArtwork extends StatelessWidget {
  const _CategoryArtwork({required this.category, required this.size});

  final HomeCategory category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    return AppNetworkImage(
      url: category.iconUrl,
      fit: BoxFit.contain,
      allowRelative: true,
      freshness: const Duration(days: 30),
      placeholder: Center(
        child: Icon(Icons.restaurant_menu_rounded,
            size: size * .65, color: colors.primary),
      ),
    );
  }
}
