import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';

/// The cart's only footer: the checkout button. The price breakdown lives on
/// the checkout review page, where the delivery fee is known.
class CartCheckoutPanel extends StatelessWidget {
  const CartCheckoutPanel({
    this.onCheckout,
    super.key,
  });

  final VoidCallback? onCheckout;

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).cart;
    return AppButton(
      key: const Key('cart_checkout_button'),
      text: copy.checkout,
      icon: const Icon(Icons.arrow_forward_rounded),
      onPressed: onCheckout,
    );
  }
}

class CartPriceBreakdown extends StatelessWidget {
  const CartPriceBreakdown({required this.subTotal, required this.stale,
      this.deliveryRequested = true, super.key});
  final bool deliveryRequested;
  final num subTotal;
  final bool stale;

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).cart;
    return Column(children: [
      _SummaryRow(label: copy.subTotal, value: stale ? copy.pricesPending : copy.amount(subTotal),
          valueKey: const Key('cart_subtotal')),
      if (deliveryRequested)
        _SummaryRow(label: copy.deliveryShipping, value: copy.deliveryAtCheckout, muted: true),
      const Divider(),
      _SummaryRow(label: copy.total, value: copy.deliveryAtCheckout, strong: true),
    ]);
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
