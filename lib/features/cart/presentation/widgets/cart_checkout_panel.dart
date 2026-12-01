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
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return CustomPaint(
      painter: _TicketPainter(colors.iconSurface, colors.surface, rtl),
      child: Row(children: [
        SizedBox(width: 48, child: Center(child: RotatedBox(
          quarterTurns: rtl ? 1 : 3,
          child: Text(copy.discount, style: Theme.of(context).textTheme.labelLarge),
        ))),
        Expanded(child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(copy.promoUnavailable, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: TextField(enabled: false, decoration: InputDecoration(
                isDense: true, filled: true, hintText: copy.promoCode,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none)))),
              const SizedBox(width: 6),
              Tooltip(message: copy.promoUnavailable,
                  child: FilledButton(onPressed: null, child: Text(copy.apply))),
            ]),
          ]),
        )),
      ]),
    );
  }
}

class _TicketPainter extends CustomPainter {
  const _TicketPainter(this.fill, this.perforation, this.rtl);
  final Color fill, perforation;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final x = rtl ? size.width - 48 : 48.0;
    final paint = Paint()..color = fill;
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(18)), paint);
    paint.color = perforation;
    for (final y in [0.0, size.height]) {
      canvas.drawCircle(Offset(x, y), 6, paint);
    }
    paint.strokeWidth = 2;
    for (double y = 10; y < size.height - 10; y += 9) {
      canvas.drawLine(Offset(x, y), Offset(x, y + 5), paint);
    }
  }

  @override
  bool shouldRepaint(_TicketPainter old) =>
      old.fill != fill || old.perforation != perforation || old.rtl != rtl;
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
