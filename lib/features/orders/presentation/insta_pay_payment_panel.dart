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
    this.autoOpen = false,
    this.launch = launchUrl,
    super.key,
  });

  final String? storeName;
  final InstaPayPayment payment;
  final bool canPay;
  final bool autoOpen;
  final Future<bool> Function(Uri, {LaunchMode mode}) launch;

  @override
  State<InstaPayPaymentPanel> createState() => _InstaPayPaymentPanelState();
}

class _InstaPayPaymentPanelState extends State<InstaPayPaymentPanel> {
  bool _opening = false;

  bool get _pending =>
      widget.canPay && widget.payment.status == InstaPayStatus.pending;

  @override
  void initState() {
    super.initState();
    if (!widget.autoOpen) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.autoOpen) _open(copyAmount: true);
    });
  }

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

  Future<void> _open({bool copyAmount = false}) async {
    final payment = widget.payment;
    final link = payment.destination.link;
    if (_opening || !_pending || link == null || !_isCurrent) return;
    final copy = AppLocalizations.of(context).orders;
    setState(() => _opening = true);
    try {
      if (copyAmount) {
        try {
          await Clipboard.setData(ClipboardData(text: payment.amountToCopy));
        } catch (_) {
          _message(copy.instaPayCopyFailed);
        }
        if (!mounted || !_pending || payment != widget.payment || !_isCurrent) {
          return;
        }
      }
      if (await _launch(link, LaunchMode.externalNonBrowserApplication)) return;
      if (!mounted || !_pending || payment != widget.payment || !_isCurrent) {
        return;
      }
      if (!await _launch(link, LaunchMode.externalApplication)) {
        _message(copy.instaPayOpenFailed);
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<bool> _launch(Uri link, LaunchMode mode) async {
    try {
      return await widget.launch(link, mode: mode);
    } catch (_) {
      return false;
    }
  }

  bool get _isCurrent => ModalRoute.of(context)?.isCurrent != false;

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
          if (widget.storeName case final name? when name.trim().isNotEmpty)
            Text(name),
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
