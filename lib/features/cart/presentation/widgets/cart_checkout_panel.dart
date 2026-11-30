import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';

/// Address, promo and pricing details at the end of the cart list.
class CartCheckoutPanel extends StatefulWidget {
  const CartCheckoutPanel({
    required this.subTotal,
    required this.onApplyPromo,
    this.addressSection,
    this.pricesAreStale = false,
    super.key,
  });

  final num subTotal;
  final ValueChanged<String> onApplyPromo;
  final Widget? addressSection;
  final bool pricesAreStale;

  @override
  State<CartCheckoutPanel> createState() => _CartCheckoutPanelState();
}

class _CartCheckoutPanelState extends State<CartCheckoutPanel> {
  final TextEditingController _promo = TextEditingController();

  @override
  void dispose() {
    _promo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).cart;
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;

    final amount = widget.pricesAreStale
        ? copy.pricesPending
        : copy.amount(widget.subTotal);

    return DecoratedBox(
      key: const Key('cart_checkout_panel'),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: .06),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _UnavailablePanelRow(
                  icon: Icons.access_time,
                  title: copy.orderTime,
                  value: copy.orderTimeUnavailable),
              const SizedBox(height: AppSpacing.sm),
              if (widget.addressSection != null) ...[
                widget.addressSection!,
                const SizedBox(height: AppSpacing.sm)
              ],
              _UnavailablePanelRow(
                  icon: Icons.notes_rounded,
                  title: copy.additionalDetails,
                  value: copy.orderTimeUnavailable),
              const SizedBox(height: AppSpacing.sm),
              Text(copy.promoUnavailable,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: colors.mutedText)),
              const SizedBox(height: AppSpacing.xs),
              _PromoField(
                controller: _promo,
                hint: copy.promoCode,
                applyLabel: copy.apply,
                onApply: () => widget.onApplyPromo(_promo.text.trim()),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                copy.orderSummary,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: colors.headingText,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              _SummaryRow(
                label: copy.subTotal,
                value: amount,
                valueKey: const Key('cart_subtotal'),
              ),
              const SizedBox(height: AppSpacing.xxs),
              _SummaryRow(
                label: copy.deliveryShipping,
                value: copy.deliveryAtCheckout,
                muted: true,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Divider(height: 1, color: colors.divider),
              ),
              _SummaryRow(
                label: copy.total,
                value: copy.deliveryAtCheckout,
                strong: true,
                valueKey: const Key('cart_total'),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(copy.checkoutUnavailable,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: colors.mutedText)),
              const SizedBox(height: AppSpacing.xs),
            ],
          ),
      ),
    );
  }
}

class _UnavailablePanelRow extends StatelessWidget {
  const _UnavailablePanelRow(
      {required this.icon, required this.title, required this.value});
  final IconData icon;
  final String title, value;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    return Semantics(
        enabled: false,
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
              color: colors.iconSurface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.border)),
          child: Row(children: [
            Icon(icon, color: colors.mutedText),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(title, style: Theme.of(context).textTheme.titleSmall),
                  Text(value,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: colors.mutedText))
                ]))
          ]),
        ));
  }
}

class _PromoField extends StatelessWidget {
  const _PromoField({
    required this.controller,
    required this.hint,
    required this.applyLabel,
    required this.onApply,
  });

  final TextEditingController controller;
  final String hint;
  final String applyLabel;
  final VoidCallback onApply;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.iconSurface,
        borderRadius: AppRadius.pillRadius,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: TextField(
              key: const Key('cart_promo_field'),
              controller: controller,
              enabled: false,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => onApply(),
              style: theme.textTheme.bodyLarge?.copyWith(
                color: colors.bodyText,
              ),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: theme.textTheme.bodyLarge?.copyWith(
                  color: colors.mutedText,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                contentPadding: const EdgeInsetsDirectional.only(
                  start: AppSpacing.md,
                  end: AppSpacing.xs,
                  top: AppSpacing.sm,
                  bottom: AppSpacing.sm,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(4),
            child: Material(
              color: colors.primary,
              shape: const StadiumBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const Key('cart_promo_apply'),
                onTap: null,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: 44,
                    minWidth: 84,
                  ),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      child: Text(
                        applyLabel,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: colors.onPrimary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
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
