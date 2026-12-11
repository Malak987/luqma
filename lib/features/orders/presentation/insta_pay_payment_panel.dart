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
    this.beforeOpen,
    super.key,
  });

  final String? storeName;
  final InstaPayPayment payment;
  final bool canPay;
  final bool autoOpen;
  final Future<bool> Function(Uri, {LaunchMode mode}) launch;

  /// Runs before InstaPay opens; returning false cancels the launch.
  final Future<bool> Function()? beforeOpen;

  @override
  State<InstaPayPaymentPanel> createState() => _InstaPayPaymentPanelState();
}

class _InstaPayPaymentPanelState extends State<InstaPayPaymentPanel> {
  bool _opening = false;

  bool get _canAct => widget.canPay && !_opening;

  @override
  void initState() {
    super.initState();
    if (!widget.autoOpen) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.autoOpen) _open(copyAmount: true, auto: true);
    });
  }

  void _message(String text) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _copy(String value, String success, String failure) async {
    if (!widget.canPay) return;
    try {
      await Clipboard.setData(ClipboardData(text: value));
      _message(success);
    } catch (_) {
      _message(failure);
    }
  }

  Future<void> _open({bool copyAmount = false, bool auto = false}) async {
    final payment = widget.payment;
    final link = payment.destination.link;
    final copy = AppLocalizations.of(context).orders;
    if (_opening || !widget.canPay) return;
    // An explicit tap must never fail silently.
    if (link == null || !_isTrusted(link)) {
      _message(copy.instaPayOpenFailed);
      return;
    }
    if (auto && !_isCurrent) return;
    setState(() => _opening = true);
    try {
      if (widget.beforeOpen != null &&
          (!await widget.beforeOpen!() ||
              !mounted ||
              !widget.canPay ||
              (auto && !_isCurrent))) {
        return;
      }
      if (copyAmount) {
        try {
          await Clipboard.setData(ClipboardData(text: payment.amountToCopy));
        } catch (_) {
          _message(copy.instaPayCopyFailed);
        }
        if (!mounted || !widget.canPay || payment != widget.payment || (auto && !_isCurrent)) {
          return;
        }
      }
      if (await _launch(link, LaunchMode.externalNonBrowserApplication)) return;
      if (!mounted || !widget.canPay || payment != widget.payment) return;
      if (await _launch(link, LaunchMode.externalApplication)) return;
      if (await _launch(link, LaunchMode.platformDefault)) return;
      try {
        await Clipboard.setData(ClipboardData(text: link.toString()));
      } catch (_) {}
      _message(copy.instaPayOpenFailed);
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

  static bool _isTrusted(Uri uri) =>
      uri.scheme == 'https' &&
      uri.host.toLowerCase() == 'ipn.eg' &&
      uri.userInfo.isEmpty &&
      (!uri.hasPort || uri.port == 443);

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
          if (widget.canPay) ...[
            Text(copy.instaPayPending),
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
                    onPressed: _canAct ? () => _open() : null,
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
