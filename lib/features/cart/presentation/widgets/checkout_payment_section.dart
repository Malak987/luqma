import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/payments/insta_pay_destination.dart';
import '../../../orders/presentation/tracking_surface.dart';

class CheckoutPaymentSection extends StatelessWidget {
  const CheckoutPaymentSection({
    required this.destination,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final InstaPayDestination? destination, selected;
  final ValueChanged<InstaPayDestination?>? onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final copy = l10n.orders;
    final scheme = Theme.of(context).colorScheme;
    final payee = destination;

    Widget option({
      required Key key,
      required IconData icon,
      required String title,
      required bool active,
      required VoidCallback? onTap,
      String? subtitle,
      Key? iconKey,
    }) =>
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: ListTile(
            key: key,
            enabled: onTap != null,
            selected: active,
            selectedTileColor: scheme.primary.withValues(alpha: 0.08),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color: active ? scheme.primary : scheme.outlineVariant,
                width: active ? 1.5 : 1,
              ),
            ),
            leading: Icon(icon, key: iconKey),
            title: Text(title),
            subtitle: subtitle == null ? null : Text(subtitle),
            trailing: Icon(active
                ? Icons.radio_button_checked
                : Icons.radio_button_unchecked),
            onTap: onTap,
          ),
        );

    return TrackingSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.cart.payment,
              style: Theme.of(context).textTheme.titleMedium),
          option(
            key: const Key('checkout_payment_cash'),
            icon: Icons.payments_outlined,
            title: copy.cash,
            active: selected == null,
            onTap: onSelected == null ? null : () => onSelected!(null),
          ),
          option(
            key: const Key('checkout_payment_instapay'),
            iconKey: const Key('checkout_instapay_mark'),
            icon: Icons.account_balance_wallet_outlined,
            title: copy.instaPay,
            subtitle: payee == null ? copy.instaPayNotOffered : null,
            active: payee != null && selected == payee,
            onTap: payee == null || onSelected == null
                ? null
                : () => onSelected!(payee),
          ),
          if (selected != null && selected != payee)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(copy.instaPayUnavailable),
            ),
        ],
      ),
    );
  }
}
