import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../orders/domain/order_repository.dart';

class DiningActivity extends StatefulWidget {
  const DiningActivity({required this.owner, super.key});
  final String owner;
  @override
  State<DiningActivity> createState() => _DiningActivityState();
}

class _DiningActivityState extends State<DiningActivity> {
  late Future<({num? spend, List<int> counts, DateTime today})> _activity = _load();

  Future<({num? spend, List<int> counts, DateTime today})> _load() async {
    final owner = widget.owner.toLowerCase();
    final getOrders = sl<GetMyOrdersUseCase>();
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    final counts = List.filled(7, 0);
    final seen = <String>{};
    num? spend = 0;
    for (var number = 1; mounted; number++) {
      final page = await getOrders(number, 5);
      final previous = seen.length;
      for (final order in page.items) {
        if (!seen.add(order.id) || order.status != 5) continue;
        if (order.userId != null && order.userId!.toLowerCase() != owner) {
          throw StateError('Account changed');
        }
        final amount = order.subTotal;
        spend = spend == null || amount == null ? null : spend + amount;
        final date = order.createdDateTime?.toLocal();
        if (date == null) continue;
        final age = today.difference(DateTime.utc(date.year, date.month, date.day)).inDays;
        if (age >= 0 && age < 7) counts[6 - age]++;
      }
      if (!page.hasNextPage) break;
      if (previous == seen.length) throw StateError('Incomplete order history');
    }
    return (spend: spend, counts: counts, today: today);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final ar = l.orders.ar;
    final theme = Theme.of(context);
    return FutureBuilder(future: _activity, builder: (context, result) {
      final data = result.data;
      if (result.connectionState != ConnectionState.done) return const LinearProgressIndicator();
      if (result.hasError || data == null) return TextButton.icon(
        onPressed: () => setState(() => _activity = _load()),
        icon: const Icon(Icons.refresh), label: Text(ar ? 'إعادة تحميل نشاط الطلبات' : 'Reload order activity'));
      final peak = data.counts.reduce((a, b) => a > b ? a : b);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Card(child: ListTile(
          contentPadding: const EdgeInsets.all(14),
          leading: const CircleAvatar(child: Icon(Icons.restaurant)),
          title: Text(ar ? 'إنفاقك على الأكل' : 'Food spending'),
          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(data.spend == null ? l.orders.unknown : l.cart.amount(data.spend!),
                style: theme.textTheme.headlineSmall),
            Text(ar ? 'قيمة أصناف الطلبات المكتملة' : 'Item subtotal of completed orders'),
          ]),
          trailing: IconButton(icon: const Icon(Icons.refresh), onPressed: () => setState(() => _activity = _load()),
              tooltip: MaterialLocalizations.of(context).refreshIndicatorSemanticLabel),
        )),
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(ar ? 'نشاطك آخر ٧ أيام' : 'Last 7 days', style: theme.textTheme.titleMedium),
            Text(ar ? 'عدد الطلبات المكتملة حسب يوم الطلب' : 'Completed orders by order date'),
            const SizedBox(height: 12),
            SizedBox(height: 68, width: double.infinity, child: CustomPaint(
              painter: _ActivityLine(data.counts, peak, theme.colorScheme.primary, theme.colorScheme.secondary, ar))),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (var i = 0; i < 7; i++) Expanded(child: Column(children: [
                Text(l.orders.count(data.counts[i])),
                Text(MaterialLocalizations.of(context).formatDecimal(
                    data.today.subtract(Duration(days: 6 - i)).day)),
              ])),
            ]),
          ],
        ))),
      ]);
    });
  }
}

class _ActivityLine extends CustomPainter {
  const _ActivityLine(this.counts, this.peak, this.color, this.accent, this.rtl);
  final List<int> counts;
  final int peak;
  final Color color, accent;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    Offset? previous;
    for (var i = 0; i < counts.length; i++) {
      final x = (rtl ? counts.length - 1 - i : i) + .5;
      final point = Offset(x * size.width / counts.length,
          size.height - 6 - (peak == 0 ? 0 : counts[i] / peak * (size.height - 12)));
      if (previous == null) {
        path.moveTo(point.dx, point.dy);
      } else {
        final mid = (previous.dx + point.dx) / 2;
        path.cubicTo(mid, previous.dy, mid, point.dy, point.dx, point.dy);
      }
      previous = point;
    }
    canvas.drawPath(path, Paint()..color = color..strokeWidth = 3..style = PaintingStyle.stroke);
    if (previous != null) canvas.drawCircle(previous, 4, Paint()..color = accent);
  }

  @override
  bool shouldRepaint(_ActivityLine old) => counts != old.counts || rtl != old.rtl ||
      color != old.color || accent != old.accent;
}
