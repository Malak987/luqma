import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/payments/insta_pay_destination.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../orders/presentation/tracking_surface.dart';

class CheckoutPaymentSection extends StatelessWidget {
  const CheckoutPaymentSection({
    required this.storeName,
    required this.destination,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final String storeName;
  final InstaPayDestination? destination, selected;
  final ValueChanged<InstaPayDestination?>? onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final copy = l10n.orders;
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    final payee = destination;

    return TrackingSurface(
      color: colors.iconSurface,
      padding: EdgeInsets.zero,
      child: payee == null && selected == null
          ? ListTile(
              leading: const Icon(Icons.payments_outlined),
              title: Text(l10n.cart.payment),
              subtitle: Text(copy.cash),
              trailing: const Icon(Icons.check_circle_outline),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListTile(
                  title: Text(l10n.cart.payment),
                  leading: const Icon(Icons.payments_outlined),
                ),
                ListTile(
                  key: const Key('checkout_payment_cash'),
                  selected: selected == null,
                  leading: Icon(selected == null
                      ? Icons.check_circle_outline
                      : Icons.radio_button_unchecked),
                  title: Text(copy.cash),
                  onTap: onSelected == null ? null : () => onSelected!(null),
                ),
                if (payee != null)
                  ListTile(
                    key: const Key('checkout_payment_instapay'),
                    selected: selected == payee,
                    leading: Icon(Icons.account_balance_wallet_outlined,
                        color: colors.link),
                    trailing: Icon(selected == payee
                        ? Icons.check_circle_outline
                        : Icons.radio_button_unchecked),
                    title: Text(copy.instaPay),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(storeName),
                        if (payee.recipientName case final name?)
                          Text(copy.instaPayRecipientName(name)),
                        Text(copy.instaPayRecipient(payee.recipient)),
                        if (selected == payee)
                          Text(copy.instaPayTotalAfterOrder),
                      ],
                    ),
                    onTap: onSelected == null ? null : () => onSelected!(payee),
                  ),
                if (selected != null && selected != payee)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(copy.instaPayUnavailable),
                  ),
              ],
            ),
    );
  }
}
