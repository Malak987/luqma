import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/localization/app_localizations.dart';
import '../../address/domain/usecases/get_my_addresses_use_case.dart';
import '../../catalog/data/datasources/google_store_route_distance.dart';
import '../../catalog/domain/queries/store_query.dart';
import '../../catalog/domain/usecases/get_store_details_use_case.dart';
import '../domain/customer_order.dart';

class OrderTracking extends StatelessWidget {
  const OrderTracking(this.order, {this.observedReady, super.key});
  final CustomerOrder order;
  final DateTime? observedReady;

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).orders;
    final status = order.status;
    final delivery = order.orderType == 2;
    if (status == null || status < 0 || status > 5 ||
        ![0, 1, 2].contains(order.orderType) || (!delivery && status == 4)) {
      return ListTile(title: Text(copy.statusLabel(status)));
    }
    final colors = Theme.of(context).colorScheme;
    const icons = [Icons.receipt_long, Icons.check, Icons.soup_kitchen,
      Icons.shopping_bag_outlined, Icons.delivery_dining, Icons.task_alt];
    return Column(children: [
      if (delivery && (status == 3 || status == 4))
        _DeliveryCard(order, observedReady: observedReady, key: ValueKey((order.id, order.storeId, order.addressId))),
      if (!delivery || status < 3 || status == 5)
        Card(child: ListTile(
          leading: Icon(icons[status], color: colors.primary),
          title: Text(copy.statusLabel(status)),
        )),
    ]);
  }
}

/// A schematic of order progress. Positions follow the confirmed status.
class OrderProgressMap extends StatelessWidget {
  const OrderProgressMap(this.order, {super.key});
  final CustomerOrder order;

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).orders;
    final status = order.status;
    final delivery = order.orderType == 2;
    if (status == null || status < 0 || status > 5 ||
        ![0, 1, 2].contains(order.orderType) || (!delivery && status == 4)) {
      return const SizedBox.shrink();
    }
    final stages = delivery ? [0, 1, 2, 3, 4, 5] : [status == 0 ? 0 : 1, 2, 3, 5];
    final colors = Theme.of(context).colorScheme;
    const icons = [Icons.receipt_long, Icons.check, Icons.soup_kitchen,
      Icons.shopping_bag_outlined, Icons.delivery_dining, Icons.task_alt];
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(copy.ar ? 'مسار الطلب' : 'Order progress',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        ClipRRect(borderRadius: BorderRadius.circular(15), child: ColoredBox(
          color: colors.surfaceContainerHighest,
          child: SizedBox(height: 132, child: LayoutBuilder(builder: (context, constraints) {
            final width = constraints.maxWidth;
            final points = [for (final (index, _) in stages.indexed)
              Offset(23 + (rtl ? stages.length - index - 1 : index) *
                  (width - 46) / (stages.length - 1),
                  95 - 62 * math.sin(math.pi * index / (stages.length - 1)))];
            return Stack(children: [
              Positioned.fill(child: CustomPaint(
                  painter: _RouteIllustration(points, stages.indexOf(status), colors))),
              for (final (index, code) in stages.indexed)
                Positioned(left: points[index].dx - 16, top: points[index].dy - 16,
                  child: Semantics(label: copy.statusLabel(code), selected: code == status,
                    child: ExcludeSemantics(child: CircleAvatar(radius: 16,
                      backgroundColor: code <= status ? colors.primary : colors.surface,
                      foregroundColor: code <= status ? colors.onPrimary : colors.onSurface,
                      child: Icon(icons[code], size: 18),
                    )),
                  )),
            ]);
          })),
        )),
        const SizedBox(height: 10),
        Wrap(spacing: 12, runSpacing: 6, children: [
          for (final code in stages) Text(copy.statusLabel(code),
            style: TextStyle(color: code == status ? colors.primary : colors.onSurface,
              fontWeight: code == status ? FontWeight.w800 : FontWeight.normal)),
        ]),
      ],
    )));
  }
}

class _RouteIllustration extends CustomPainter {
  const _RouteIllustration(this.points, this.active, this.colors);
  final List<Offset> points;
  final int active;
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    final streets = Paint()..color = colors.surface..strokeWidth = 4;
    canvas.drawRect(Rect.fromLTWH(size.width * .72, 16, 34, 28),
        Paint()..color = colors.tertiaryContainer);
    for (double x = -70; x < size.width; x += 42) {
      canvas.drawLine(Offset(x, 0), Offset(x + 78, size.height), streets);
    }
    for (double y = 0; y < size.height + 50; y += 24) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y - 50), streets);
    }
    for (var index = 1; index < points.length; index++) {
      final from = points[index - 1];
      final to = points[index];
      final path = Path()..moveTo(from.dx, from.dy);
      path.lineTo((from.dx + to.dx) / 2, from.dy);
      path.lineTo(to.dx, to.dy);
      canvas.drawPath(path, Paint()
        ..color = index <= active ? colors.primary : colors.outline
        ..strokeWidth = 4
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke);
    }
  }

  @override
  bool shouldRepaint(_RouteIllustration old) =>
      old.active != active || old.colors != colors || old.points != points;
}

class _DeliveryCard extends StatefulWidget {
  const _DeliveryCard(this.order, {this.observedReady, super.key});
  final CustomerOrder order;
  final DateTime? observedReady;
  @override
  State<_DeliveryCard> createState() => _DeliveryCardState();
}

class _DeliveryCardState extends State<_DeliveryCard> {
  late final Future<Duration?> _duration = _load();
  Future<Duration?> _load() async {
    final order = widget.order;
    if (!sl.isRegistered<GoogleStoreRouteDistance>() || order.storeId == null || order.addressId == null) return null;
    final addresses = await sl<GetMyAddressesUseCase>()();
    final address = addresses.where((a) => a.id == order.addressId).firstOrNull;
    if (address == null) return null;
    final destination = (latitude: address.latitude, longitude: address.longitude);
    if (!isValidStoreOrigin(destination)) return null;
    final store = (await sl<GetStoreDetailsUseCase>()(order.storeId!)).store;
    if (!store.hasUsableCoordinates) return null;
    return sl<GoogleStoreRouteDistance>().travelTime(
        (latitude: store.latitude!, longitude: store.longitude!), destination);
  }
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final ar = l.orders.ar;
    return Card(child: Padding(padding: const EdgeInsets.all(16), child: Row(children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.order.status == 4 ? (ar ? 'جاري توصيل طلبك' : 'Your order is on the way') :
            (ar ? 'طلبك جاهز للتوصيل' : 'Ready for delivery'), style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w800)),
        FutureBuilder(future: _duration, builder: (context, result) {
          if (result.connectionState != ConnectionState.done) return const LinearProgressIndicator();
          final duration = result.data;
          if (duration == null) return Text(ar ? 'تقدير وقت الطريق غير متاح' : 'Travel time unavailable');
          final minutes = l.orders.count((duration.inSeconds / 60).ceil());
          final ready = widget.observedReady;
          if (ready != null) {
            final eta = ready.add(duration);
            if (eta.isAfter(DateTime.now())) {
              final clock = MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(eta));
              return Text(ar ? 'الوصول المتوقع حوالي $clock' : 'Estimated arrival around $clock');
            }
          }
          return Chip(avatar: const Icon(Icons.schedule, size: 17),
            label: Text(ar ? 'حوالي $minutes دقيقة من المطعم' : 'About $minutes min from the restaurant'));
        }),
      ])),
      Image.asset('assets/brand/delivery_bag.png', width: 84, height: 94, excludeFromSemantics: true),
    ])));
  }
}
