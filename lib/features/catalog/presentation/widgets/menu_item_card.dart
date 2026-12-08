import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_sizes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../../favorites/presentation/widgets/favorite_toggle_button.dart';
import '../../domain/entities/menu_item.dart';

/// One menu row, laid out like a food-delivery menu: name, description and
/// price on the start side, the photo on the end side with the add control
/// sitting on the photo. Rows are separated by dividers, not boxed in cards.
///
/// Uses the GET snapshot without inferring active promotions from prices.
class MenuItemCard extends StatelessWidget {
  const MenuItemCard({
    required this.item,
    required this.onTap,
    required this.onAdd,
    required this.onIncrement,
    required this.onDecrement,
    this.quantity = 0,
    this.isAdding = false,
    this.readOnlyLine = false,
    super.key,
  });

  final MenuItem item;
  final VoidCallback onTap;
  final VoidCallback? onAdd;
  final VoidCallback? onIncrement;
  final VoidCallback? onDecrement;

  /// Units of this exact item already in the cart (0 shows the add button).
  final int quantity;
  final bool isAdding;
  final bool readOnlyLine;

  static const double imageSize = 92;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    final arabic = AppLocalizations.of(context).locale.languageCode == 'ar';
    final name = arabic ? item.nameAr : item.nameEn;
    final description = arabic ? item.descriptionAr : item.descriptionEn;
    final hasMeta = item.isSoldByWeight || item.weight != null;

    return Semantics(
      container: true,
      button: true,
      label: name,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                          color: colors.bodyText,
                          fontWeight: FontWeight.w700),
                    ),
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: colors.mutedText, height: 1.25),
                      ),
                    ],
                    if (hasMeta) ...[
                      const SizedBox(height: AppSpacing.xxs),
                      MenuItemWeight(item: item),
                    ],
                    const SizedBox(height: AppSpacing.xs),
                    MenuItemPrice(item: item, showSaleBadge: item.hasSale),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              SizedBox.square(
                dimension: imageSize,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: AppRadius.largeRadius,
                        child: AppNetworkImage(
                          url: item.imageUrl,
                          placeholder: const MenuArtworkPlaceholder(),
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      top: 2,
                      end: 2,
                      child: FavoriteToggleButton(
                        menuItemId: item.id,
                        size: 36,
                        backgroundColor: colors.surface.withValues(alpha: .92),
                      ),
                    ),
                    PositionedDirectional(
                      bottom: -4,
                      end: -4,
                      child: _AddControl(
                        itemId: item.id,
                        quantity: quantity,
                        isAdding: isAdding,
                        readOnlyLine: readOnlyLine,
                        onAdd: onAdd,
                        onIncrement: onIncrement,
                        onDecrement: onDecrement,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact add control that sits on the photo: a round "+" while the item is
/// not in the cart, a small stepper once it is.
class _AddControl extends StatelessWidget {
  const _AddControl({
    required this.itemId,
    required this.quantity,
    required this.isAdding,
    required this.readOnlyLine,
    required this.onAdd,
    required this.onIncrement,
    required this.onDecrement,
  });

  final String itemId;
  final int quantity;
  final bool isAdding;
  final bool readOnlyLine;
  final VoidCallback? onAdd;
  final VoidCallback? onIncrement;
  final VoidCallback? onDecrement;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    final l10n = AppLocalizations.of(context);
    final copy = l10n.catalog;
    final actionColor =
        theme.brightness == Brightness.dark ? colors.link : colors.primary;

    final reduceMotion = MediaQuery.of(context).disableAnimations ||
        MediaQuery.of(context).accessibleNavigation;
    final Widget action;
    if (quantity > 0 && readOnlyLine) {
      action = DecoratedBox(
        key: ValueKey('menu_readonly_${itemId.toLowerCase()}'),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: AppRadius.pillRadius,
          border: Border.all(color: colors.border),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
          child: Text(
            l10n.cart.itemsInCart(quantity),
            style:
                theme.textTheme.labelMedium?.copyWith(color: colors.mutedText),
          ),
        ),
      );
    } else if (quantity <= 0) {
      final disabled = theme.colorScheme.onSurface;
      action = Material(
        key: ValueKey('menu_add_${itemId.toLowerCase()}'),
        color: onAdd == null
            ? Color.alphaBlend(disabled.withValues(alpha: .12), colors.surface)
            : colors.surface,
        elevation: onAdd == null ? 0 : 3,
        shadowColor: Colors.black38,
        shape: const CircleBorder(),
        child: Semantics(
          button: true,
          enabled: onAdd != null && !isAdding,
          label: copy.add,
          excludeSemantics: true,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: isAdding ? null : onAdd,
            child: SizedBox.square(
              dimension: 40,
              child: Center(
                child: isAdding
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: actionColor,
                          semanticsLabel: l10n.cart.loading,
                        ),
                      )
                    : Icon(Icons.add_rounded,
                        size: 22,
                        color: onAdd == null
                            ? disabled.withValues(alpha: .54)
                            : actionColor),
              ),
            ),
          ),
        ),
      );
    } else {
      action = Material(
        key: ValueKey('menu_stepper_${itemId.toLowerCase()}'),
        color: colors.surface,
        elevation: 3,
        shadowColor: Colors.black38,
        shape: StadiumBorder(side: BorderSide(color: actionColor)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: quantity > 1 ? l10n.cart.decrease : l10n.cart.remove,
              constraints: const BoxConstraints.tightFor(width: 34, height: 38),
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              color: actionColor,
              icon: Icon(
                  quantity > 1
                      ? Icons.remove_rounded
                      : Icons.delete_outline_rounded,
                  size: 20),
              onPressed: onDecrement,
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 18),
              child: Text(
                copy.number(quantity),
                textAlign: TextAlign.center,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: actionColor,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            IconButton(
              tooltip: l10n.cart.increase,
              constraints: const BoxConstraints.tightFor(width: 34, height: 38),
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              color: actionColor,
              icon: const Icon(Icons.add_rounded, size: 20),
              onPressed: onIncrement,
            ),
          ],
        ),
      );
    }
    return AnimatedSwitcher(
      duration:
          reduceMotion ? Duration.zero : const Duration(milliseconds: 180),
      transitionBuilder: (child, animation) => IgnorePointer(
        ignoring: child.key != action.key,
        child: FadeTransition(opacity: animation, child: child),
      ),
      child: action,
    );
  }
}

/// Shared by the card, the offers row and the product sheet. No rounding,
/// currency or discount is inferred: the old price is only shown when the item
/// really has a compare-at price above its price.
///
/// A sale price gets a highlighted underline, the old price is struck through.
class MenuItemPrice extends StatelessWidget {
  const MenuItemPrice({
    required this.item,
    this.showSaleBadge = true,
    this.stacked = false,
    super.key,
  });
  final MenuItem item;

  /// Retained for existing callers; promotion badges require a verified contract.
  final bool showSaleBadge;

  /// Old price under the current one (offer tiles) instead of beside it.
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).catalog;
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    final onSale = showSaleBadge && item.hasSale;
    final price = Text(
      copy.money(item.price),
      semanticsLabel: '${copy.price}: ${copy.money(item.price)}',
      style: theme.textTheme.titleSmall?.copyWith(
        color: theme.brightness == Brightness.dark
            ? colors.bodyText
            : colors.headingText,
        fontWeight: FontWeight.w800,
        decoration: onSale ? TextDecoration.underline : null,
        decorationColor: colors.accent,
        decorationThickness: 3,
      ),
    );
    final oldPrice = onSale
        ? Text(
            copy.money(item.compareAtPrice!),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.mutedText,
              decoration: TextDecoration.lineThrough,
              decorationColor: colors.mutedText,
            ),
          )
        : null;
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          price,
          if (oldPrice != null) ...[
            const SizedBox(height: AppSpacing.xxs),
            oldPrice,
          ],
        ],
      );
    }
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xxs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [price, if (oldPrice != null) oldPrice],
    );
  }
}

class MenuItemWeight extends StatelessWidget {
  const MenuItemWeight({required this.item, super.key});
  final MenuItem item;

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).catalog;
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xxs,
      children: [
        if (item.isSoldByWeight)
          Text(copy.soldByWeight, style: Theme.of(context).textTheme.bodySmall),
        if (item.weight != null)
          Text(
            '${copy.weight}: ${copy.number(item.weight!)}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
      ],
    );
  }
}

class MenuArtworkPlaceholder extends StatelessWidget {
  const MenuArtworkPlaceholder({super.key});
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    return ColoredBox(
      color: colors.elevatedSurface,
      child: Center(
        child: Icon(
          Icons.restaurant_menu,
          color: colors.mutedText,
          size: AppSizes.iconLarge,
        ),
      ),
    );
  }
}
