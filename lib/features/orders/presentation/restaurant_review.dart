import 'package:flutter/material.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/error/failures.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/widgets/branded_feedback_dialog.dart';
import '../domain/order_repository.dart';

class RestaurantReview extends StatefulWidget {
  const RestaurantReview(this.storeId, {super.key});
  final String storeId;
  @override
  State<RestaurantReview> createState() => _RestaurantReviewState();
}

class _RestaurantReviewState extends State<RestaurantReview> {
  int _stars = 0;
  final _comment = TextEditingController();
  bool _sending = false, _sent = false;
  Failure? _failure;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending || _sent || _stars == 0) return;
    setState(() { _sending = true; _failure = null; });
    try {
      await sl<OrderRepository>().rateStore(widget.storeId, _stars, _comment.text);
      if (!mounted) return;
      setState(() => _sent = true);
      final ar = AppLocalizations.of(context).orders.ar;
      await showDialog<void>(
        context: context,
        builder: (dialog) => BrandedFeedbackDialog(
          icon: Icons.check_circle_outline,
          title: ar ? 'شكرًا لملاحظاتك' : 'Thanks for your feedback',
          message: ar
              ? 'سنحرص على تقديم تجربة أفضل لك في المرة القادمة.'
              : 'We’ll work to make your next experience even better.',
          action: ar ? 'إغلاق' : 'Close',
          onAction: () => Navigator.pop(dialog),
        ),
      );
    } catch (error) {
      if (mounted) setState(() => _failure = error is FailureException
          ? error.failure : const Failure(FailureCode.unknown));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final ar = l.orders.ar;
    if (_sent) return ListTile(leading: const Icon(Icons.check_circle_outline),
      title: Text(ar ? 'تم إرسال تقييمك للمطعم' : 'Restaurant review sent'));
    final suggestions = _stars <= 3
        ? (ar ? ['الطلب اتأخر', 'الطلب كان ناقص', 'التغليف محتاج يتحسن']
              : ['My order was late', 'Something was missing', 'The packaging could improve'])
        : (ar ? ['التجربة عجبتني', 'عندي ملحوظة بسيطة'] : ['I enjoyed my experience', 'One small suggestion']);
    return Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(ar ? 'إيه رأيك في المطعم؟' : 'How was the restaurant?', style: Theme.of(context).textTheme.titleLarge),
        Wrap(children: [for (int i = 1; i <= 5; i++) IconButton(
          tooltip: ar ? '${l.orders.count(i)} من ٥' : '$i out of 5',
          onPressed: _sending ? null : () => setState(() => _stars = i),
          icon: Icon(i <= _stars ? Icons.star : Icons.star_border, color: Theme.of(context).colorScheme.secondary),
        )]),
        if (_stars > 0) ...[
          Wrap(spacing: 6, children: [for (final text in suggestions) ActionChip(
            label: Text(text), onPressed: _sending ? null : () {
              final current = _comment.text.trim();
              if (!current.contains(text)) _comment.text = current.isEmpty ? text : '$current. $text';
            },
          )]),
          TextField(controller: _comment, enabled: !_sending, maxLines: 3,
            decoration: InputDecoration(labelText: ar ? 'تعليقك (اختياري)' : 'Comment (optional)')),
          if (_failure != null) Text(l.orders.failure(_failure!)),
          FilledButton(onPressed: _sending ? null : _send, child: Text(ar ? 'إرسال التقييم' : 'Send review')),
        ],
      ],
    )));
  }
}
