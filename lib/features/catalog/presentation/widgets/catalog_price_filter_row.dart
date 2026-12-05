import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/queries/store_filters.dart';

class CatalogPriceFilterRow extends StatelessWidget {
  const CatalogPriceFilterRow({
    required this.range,
    required this.onTap,
    required this.onClear,
    super.key,
  });

  final StorePriceRange? range;
  final VoidCallback? onTap;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    final copy = AppLocalizations.of(context).catalog;
    final active = range != null;
    return Material(
      color: active
          ? colors.primary.withValues(alpha: .07)
          : theme.brightness == Brightness.dark
              ? colors.elevatedSurface
              : colors.background.withValues(alpha: .6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: active ? colors.primary : colors.border),
      ),
      child: InkWell(
        customBorder:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md, vertical: 14),
          child: Row(
            children: [
              Icon(Icons.payments_outlined, color: colors.accent),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  active
                      ? copy.priceRangeText(range!.min, range!.max)
                      : copy.anyPrice,
                  style: theme.textTheme.bodyLarge?.copyWith(
                      color: active ? colors.link : colors.bodyText,
                      fontWeight: FontWeight.w700),
                ),
              ),
              if (active)
                IconButton(
                  key: const Key('filters_price_clear'),
                  tooltip: copy.clearFilters,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.close_rounded,
                      size: 18, color: colors.mutedText),
                  onPressed: onClear,
                )
              else
                Icon(
                  Icons.chevron_right_rounded,
                  color: colors.mutedText,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
