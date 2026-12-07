import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';

/// The cart's only footer: the checkout button. The price breakdown lives on
/// the checkout review page, where the delivery fee is known.
class CartCheckoutPanel extends StatefulWidget {
  const CartCheckoutPanel({
    this.onCheckout,
    super.key,
  });

  final Future<void> Function()? onCheckout;

  @override
  State<CartCheckoutPanel> createState() => _CartCheckoutPanelState();
}

class _CartCheckoutPanelState extends State<CartCheckoutPanel> {
  bool _opening = false;

  Future<void> _open() async {
    final checkout = widget.onCheckout;
    if (_opening || checkout == null) return;
    setState(() => _opening = true);
    try {
      await checkout();
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).cart;
    return AppButton(
      key: const Key('cart_checkout_button'),
      text: copy.checkout,
      width: double.infinity,
      loading: _opening,
      icon: const Icon(Icons.arrow_forward_rounded),
      onPressed: widget.onCheckout == null ? null : _open,
    );
  }
}

class CartPriceBreakdown extends StatelessWidget {
  const CartPriceBreakdown(
      {required this.subTotal,
      required this.stale,
      this.deliveryRequested = true,
      this.estimatedFee,
      this.dineIn = false,
      this.estimatedDiscount,
      super.key});
  final bool deliveryRequested, dineIn;
  final num subTotal;
  final num? estimatedFee, estimatedDiscount;
  final bool stale;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final copy = l.cart;
    final fee = stale ? null : estimatedFee;
    final discount = stale ? null : estimatedDiscount;
    final estimatedTotal =
        (deliveryRequested && fee != null) || discount != null;
    final total = subTotal - (discount ?? 0) + (fee ?? 0);
    return Column(children: [
      _SummaryRow(
          label: copy.subTotal,
          value: stale ? copy.pricesPending : copy.amount(subTotal),
          valueKey: const Key('cart_subtotal')),
      if (deliveryRequested)
        _SummaryRow(
            label: copy.deliveryShipping,
            value: fee == null ? copy.deliveryAtCheckout : copy.amount(fee),
            muted: true),
      if (discount != null && discount > 0)
        DecoratedBox(
          decoration: BoxDecoration(
            color: (Theme.of(context).extension<AppSemanticColors>() ??
                    AppSemanticColors.light)
                .iconSurface,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            child: _SummaryRow(
              label: l.offers.estimatedDiscount,
              value: '− ${copy.amount(discount)}',
              valueKey: const Key('checkout_offer_discount'),
              strong: true,
            ),
          ),
        ),
      const Divider(),
      _SummaryRow(
        label: dineIn
            ? l.offers.dineInPricing
            : estimatedTotal
                ? (l.orders.ar ? 'الإجمالي التقديري' : 'Estimated total')
                : copy.total,
        value: stale
            ? copy.pricesPending
            : !deliveryRequested || fee != null
                ? copy.amount(total)
                : copy.deliveryAtCheckout,
        strong: true,
      ),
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
