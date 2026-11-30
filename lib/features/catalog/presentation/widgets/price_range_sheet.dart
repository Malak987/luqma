import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/queries/store_filters.dart';

/// Bottom sheet that picks the upper bound of a price band on a stepped track.
///
/// The lower bound is the first stop; moving the thumb moves the upper bound.
/// Returns the chosen [StorePriceRange] when applied, or null when dismissed.
class PriceRangeSheet extends StatefulWidget {
  const PriceRangeSheet({this.initial, super.key});

  /// The stops the track snaps to.
  static const List<int> stops = <int>[0, 99, 500, 1000, 2500, 5000, 10000];

  final StorePriceRange? initial;

  static Future<StorePriceRange?> show(
    BuildContext context, {
    StorePriceRange? initial,
  }) {
    return showModalBottomSheet<StorePriceRange>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => PriceRangeSheet(initial: initial),
    );
  }

  @override
  State<PriceRangeSheet> createState() => _PriceRangeSheetState();
}

class _PriceRangeSheetState extends State<PriceRangeSheet> {
  late RangeValues _range;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _range = RangeValues(initial?.min.toDouble() ?? 0,
        initial?.max.toDouble() ?? PriceRangeSheet.stops.last.toDouble());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    final isDark = theme.brightness == Brightness.dark;
    final copy = AppLocalizations.of(context).catalog;
    final ceiling = PriceRangeSheet.stops.last.toDouble();

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: colors.divider,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  _RoundIconButton(
                    key: const Key('price_range_close'),
                    icon: Icons.close_rounded,
                    tooltip: copy.close,
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                  const Spacer(),
                  Text(
                    copy.setPriceRange,
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: colors.headingText,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: isDark ? colors.accent : colors.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              // Summary of the chosen band.
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                decoration: BoxDecoration(
                  color: isDark
                      ? colors.elevatedSurface
                      : colors.background.withValues(alpha: .7),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark
                        ? colors.accent.withValues(alpha: .45)
                        : colors.border,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.payments_outlined,
                        size: 18, color: colors.accent),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      isDark ? copy.currentRange : copy.selectedBudget,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: colors.mutedText),
                    ),
                    const Spacer(),
                    Flexible(
                      child: Container(
                        key: const Key('price_range_summary'),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: isDark ? Colors.transparent : colors.surface,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          copy.priceRangeText(_range.start.round(), _range.end.round()),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: isDark ? colors.accent : colors.primary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              RangeSlider(
                values: _range,
                max: ceiling, divisions: ceiling.toInt(),
                labels: RangeLabels(copy.grouped(_range.start.round()), copy.grouped(_range.end.round())),
                onChanged: (values) => setState(() {
                  _range = values;
                }),
              ),
              const SizedBox(height: AppSpacing.xl),
              FilledButton.icon(
                key: const Key('price_range_apply'),
                style: FilledButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: colors.onPrimary,
                  minimumSize: const Size.fromHeight(54),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18)),
                ),
                onPressed: () => Navigator.of(context).pop(
                  StorePriceRange(min: _range.start.round(), max: _range.end.round()),
                ),
                icon: Icon(Icons.check_rounded, color: colors.accent),
                label: Text(
                  copy.applyPriceRange,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Theme.of(context).brightness == Brightness.dark
            ? colors.elevatedSurface
            : colors.background,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox.square(
            dimension: 40,
            child: Icon(icon, size: 20, color: colors.headingText),
          ),
        ),
      ),
    );
  }
}
