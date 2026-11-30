import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';

/// Keep actionable delivery details outside the receipt.
class CartCheckoutPanel extends StatelessWidget {
  const CartCheckoutPanel({
    required this.subTotal,
    this.addressSection,
    this.pricesAreStale = false,
    super.key,
  });

  final num subTotal;
  final Widget? addressSection;
  final bool pricesAreStale;

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).cart;
    final theme = Theme.of(context);
    final colors = theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    return Column(
      key: const Key('cart_checkout_panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (addressSection != null) ...[
          addressSection!,
          const SizedBox(height: AppSpacing.md),
        ],
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: colors.border),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(copy.orderSummary, style: theme.textTheme.titleMedium),
              const SizedBox(height: AppSpacing.sm),
              _SummaryRow(label: copy.subTotal,
                  value: pricesAreStale ? copy.pricesPending : copy.amount(subTotal),
                  valueKey: const Key('cart_subtotal')),
              _SummaryRow(label: copy.deliveryShipping, value: copy.deliveryAtCheckout, muted: true),
            ]),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(copy.checkoutUnavailable, style: theme.textTheme.bodySmall?.copyWith(color: colors.mutedText)),
      ],
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.valueKey,
    this.muted = false,
    this.strong = false,
  });

  final String label;
  final String value;
  final Key? valueKey;
  final bool muted;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    final labelStyle =
        (strong ? theme.textTheme.titleMedium : theme.textTheme.bodyMedium)
            ?.copyWith(
      color: strong ? colors.headingText : colors.mutedText,
      fontWeight: strong ? FontWeight.w800 : FontWeight.w500,
    );
    final valueStyle =
        (strong ? theme.textTheme.titleMedium : theme.textTheme.bodyMedium)
            ?.copyWith(
      color: muted
          ? colors.mutedText
          : strong
              ? colors.headingText
              : colors.bodyText,
      fontWeight: muted ? FontWeight.w500 : FontWeight.w800,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked = constraints.maxWidth < 280 ||
            MediaQuery.textScalerOf(context).scale(1) > 1.4;
        final labelWidget = Text(label, style: labelStyle);
        final valueWidget = Text(
          value,
          key: valueKey,
          textAlign: TextAlign.end,
          style: valueStyle,
        );
        if (stacked) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                labelWidget,
                const SizedBox(height: AppSpacing.xxs),
                valueWidget
              ],
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: labelWidget),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: valueWidget),
            ],
          ),
        );
      },
    );
  }
}

class CartCheckoutBar extends StatelessWidget {
  const CartCheckoutBar({required this.subTotal, required this.stale, super.key});
  final num subTotal;
  final bool stale;

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).cart;
    return Material(
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(children: [
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(copy.subTotal, style: Theme.of(context).textTheme.labelMedium),
              Text(stale ? copy.pricesPending : copy.amount(subTotal),
                  style: Theme.of(context).textTheme.titleMedium),
            ],
          )),
          const SizedBox(width: 12),
          Expanded(child: AppButton(
            key: const Key('cart_checkout_button'),
            text: copy.checkout,
            enabled: false,
            onPressed: null,
          )),
        ]),
      ),
    );
  }
}
