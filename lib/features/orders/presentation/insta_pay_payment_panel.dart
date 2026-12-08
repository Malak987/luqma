import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/localization/app_localizations.dart';
import '../domain/insta_pay_payment.dart';
import 'tracking_surface.dart';

class InstaPayPaymentPanel extends StatefulWidget {
  const InstaPayPaymentPanel({
    required this.storeName,
    required this.payment,
    required this.canPay,
    this.launch = launchUrl,
    super.key,
  });

  final String storeName;
  final InstaPayPayment payment;
  final bool canPay;
  final Future<bool> Function(Uri, {LaunchMode mode}) launch;

  @override
  State<InstaPayPaymentPanel> createState() => _InstaPayPaymentPanelState();
}

class _InstaPayPaymentPanelState extends State<InstaPayPaymentPanel> {
  bool _opening = false;

  bool get _pending =>
      widget.canPay && widget.payment.status == InstaPayStatus.pending;

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _copy(String value, String success, String failure) async {
    if (!_pending) return;
    try {
      await Clipboard.setData(ClipboardData(text: value));
      _message(success);
    } catch (_) {
      _message(failure);
    }
  }

  Future<void> _open() async {
    final link = widget.payment.destination.link;
    if (_opening || !_pending || link == null) return;
    final copy = AppLocalizations.of(context).orders;
    setState(() => _opening = true);
    try {
      if (!await widget.launch(link, mode: LaunchMode.externalApplication)) {
        _message(copy.instaPayOpenFailed);
      }
    } catch (_) {
      _message(copy.instaPayOpenFailed);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).orders;
    final payment = widget.payment;
    final destination = payment.destination;
    return TrackingSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(copy.instaPay, style: Theme.of(context).textTheme.titleMedium),
          Text(widget.storeName),
          if (destination.recipientName case final name?)
            Text(copy.instaPayRecipientName(name)),
          Text(copy.instaPayRecipient(destination.recipient)),
          Text(copy.instaPayAmount(payment.amountToCopy)),
          const SizedBox(height: 8),
          Text(switch (payment.status) {
            InstaPayStatus.pending => copy.instaPayPending,
            InstaPayStatus.verified => copy.instaPayVerified,
            InstaPayStatus.rejected => copy.instaPayRejected,
          }),
          if (_pending) ...[
            const SizedBox(height: 8),
            if (destination.link == null) Text(copy.instaPayManualTransfer),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                OutlinedButton.icon(
                  key: const Key('instapay_copy_amount'),
                  onPressed: () => _copy(payment.amountToCopy,
                      copy.instaPayCopied, copy.instaPayCopyFailed),
                  icon: const Icon(Icons.copy_outlined),
                  label: Text(copy.instaPayCopyAmount),
                ),
                if (destination.link == null)
                  OutlinedButton.icon(
                    key: const Key('instapay_copy_recipient'),
                    onPressed: () => _copy(
                        destination.recipient,
                        copy.instaPayRecipientCopied,
                        copy.instaPayRecipientCopyFailed),
                    icon: const Icon(Icons.copy_outlined),
                    label: Text(copy.instaPayCopyRecipient),
                  )
                else
                  FilledButton.icon(
                    key: const Key('instapay_open'),
                    onPressed: _opening ? null : _open,
                    icon: const Icon(Icons.open_in_new),
                    label: Text(copy.instaPayOpen),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
