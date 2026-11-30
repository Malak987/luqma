import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';

class CartCheckoutPanel extends StatelessWidget {
  const CartCheckoutPanel({
    required this.subTotal,
    this.pricesAreStale = false,
    this.onCheckout,
    super.key,
  });

  final num subTotal;
  final bool pricesAreStale;
  final VoidCallback? onCheckout;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final copy = AppLocalizations.of(context).cart;
    final colors = theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    return Material(
      key: const Key('cart_checkout_panel'),
      color: colors.surface,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const _PromoTicket(),
          const SizedBox(height: AppSpacing.md),
          CartPriceBreakdown(subTotal: subTotal, stale: pricesAreStale),
          const SizedBox(height: AppSpacing.md),
          AppButton(key: const Key('cart_checkout_button'), text: copy.checkout,
              icon: const Icon(Icons.arrow_forward_rounded), onPressed: onCheckout),
        ]),
      ),
    );
  }
}

class _PromoTicket extends StatelessWidget {
  const _PromoTicket();

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).cart;
    final colors = Theme.of(context).extension<AppSemanticColors>() ?? AppSemanticColors.light;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: colors.iconSurface, borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Icon(Icons.local_offer_outlined, color: colors.link),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(copy.promoUnavailable, style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 6),
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
            SizedBox(width: 120, child: TextField(enabled: false,
                decoration: InputDecoration(isDense: true, hintText: copy.promoCode))),
            FilledButton(onPressed: null, child: Text(copy.apply)),
          ]),
        ])),
      ]),
    );
  }
}

class CartPriceBreakdown extends StatelessWidget {
  const CartPriceBreakdown({required this.subTotal, required this.stale, super.key});
  final num subTotal;
  final bool stale;

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).cart;
    return Column(children: [
      _SummaryRow(label: copy.subTotal, value: stale ? copy.pricesPending : copy.amount(subTotal),
          valueKey: const Key('cart_subtotal')),
      _SummaryRow(label: copy.shippingAndTax, value: copy.unavailable, muted: true),
      const Divider(),
      _SummaryRow(label: copy.total, value: copy.pricesPending, strong: true),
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
