import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/payments/insta_pay_destination.dart';
import '../../../../core/theme/app_colors.dart';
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
                ),
                ListTile(
                  key: const Key('checkout_payment_cash'),
                  selected: selected == null,
                  leading: const Icon(Icons.payments_outlined),
                  trailing: Icon(selected == null
                      ? Icons.check_circle_outline
                      : Icons.radio_button_unchecked),
                  title: Text(copy.cash),
                  onTap: onSelected == null ? null : () => onSelected!(null),
                ),
                if (payee != null)
                  ListTile(
                    key: const Key('checkout_payment_instapay'),
                    selected: selected == payee,
                    leading: const ExcludeSemantics(
                      child: CircleAvatar(
                        key: Key('checkout_instapay_mark'),
                        radius: 17,
                        backgroundColor: Color(0xff532884),
                        foregroundColor: Colors.white,
                        child: Padding(
                          padding: EdgeInsets.all(5),
                          child: FittedBox(
                            child: Text('IP',
                                style: TextStyle(fontWeight: FontWeight.w800)),
                          ),
                        ),
                      ),
                    ),
                    trailing: Icon(selected == payee
                        ? Icons.check_circle_outline
                        : Icons.radio_button_unchecked),
                    title: Text(copy.instaPay),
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
