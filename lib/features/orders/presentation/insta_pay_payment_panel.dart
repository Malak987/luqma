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

  Future<void> _copyAmount() async {
    if (!_pending) return;
    final copy = AppLocalizations.of(context).orders;
    try {
      await Clipboard.setData(ClipboardData(text: widget.payment.amountToCopy));
      _message(copy.instaPayCopied);
    } catch (_) {
      _message(copy.instaPayCopyFailed);
    }
  }

  Future<void> _open() async {
    if (_opening || !_pending) return;
    final copy = AppLocalizations.of(context).orders;
    setState(() => _opening = true);
    try {
      if (!await widget.launch(widget.payment.destination.link,
          mode: LaunchMode.externalApplication)) {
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
    return TrackingSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(copy.instaPay, style: Theme.of(context).textTheme.titleMedium),
          Text(widget.storeName),
          Text(copy.instaPayRecipient(payment.destination.recipient)),
          Text(copy.instaPayAmount(payment.amountToCopy)),
          const SizedBox(height: 8),
          Text(switch (payment.status) {
            InstaPayStatus.pending => copy.instaPayPending,
            InstaPayStatus.verified => copy.instaPayVerified,
            InstaPayStatus.rejected => copy.instaPayRejected,
          }),
          if (_pending) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                OutlinedButton.icon(
                  key: const Key('instapay_copy_amount'),
                  onPressed: _copyAmount,
                  icon: const Icon(Icons.copy_outlined),
                  label: Text(copy.instaPayCopyAmount),
                ),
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
