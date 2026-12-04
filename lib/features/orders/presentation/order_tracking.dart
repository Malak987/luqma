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
    final stages = delivery ? [0, 1, 2, 3, 4, 5] : [status == 0 ? 0 : 1, 2, 3, 5];
    final colors = Theme.of(context).colorScheme;
    const icons = [Icons.receipt_long, Icons.check, Icons.soup_kitchen,
      Icons.shopping_bag_outlined, Icons.delivery_dining, Icons.task_alt];
    return Column(children: [
      if (delivery && (status == 3 || status == 4))
        _DeliveryCard(order, observedReady: observedReady, key: ValueKey((order.id, order.storeId, order.addressId))),
      Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(
        children: [for (final (index, code) in stages.indexed)
          Row(children: [
            SizedBox(width: 84, height: 52, child: CustomPaint(
              painter: _Road(index, stages.length, colors.outlineVariant,
                Directionality.of(context) == TextDirection.rtl),
              child: Align(alignment: index.isEven ? AlignmentDirectional.centerStart :
                  AlignmentDirectional.centerEnd, child: CircleAvatar(
                radius: 18, backgroundColor: code <= status ? colors.primary : colors.surfaceContainerHighest,
                child: Icon(icons[code], size: 19, color: code <= status ? colors.onPrimary : colors.onSurfaceVariant),
              )),
            )),
            const SizedBox(width: 12),
            Expanded(child: Semantics(selected: code == status, child: Text(copy.statusLabel(code),
              style: TextStyle(fontWeight: code == status ? FontWeight.bold : FontWeight.normal)))),
          ]),
        ],
      ))),
    ]);
  }
}

class _Road extends CustomPainter {
  const _Road(this.index, this.count, this.color, this.rtl);
  final int index, count;
  final Color color;
  final bool rtl;
  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.width / 2;
    final x = index.isEven != rtl ? 18.0 : size.width - 18;
    final node = Offset(x, size.height / 2);
    final paint = Paint()..color = color..strokeWidth = 3;
    if (index > 0) canvas.drawLine(Offset(middle, 0), node, paint);
    if (index + 1 < count) canvas.drawLine(node, Offset(middle, size.height), paint);
  }
  @override
  bool shouldRepaint(_Road old) => old.index != index || old.count != count ||
      old.rtl != rtl || old.color != color;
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
    return Card(child: Padding(padding: const EdgeInsets.all(12), child: Row(children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.order.status == 4 ? (ar ? 'جاري توصيل طلبك' : 'Your order is on the way') :
            (ar ? 'طلبك جاهز للتوصيل' : 'Ready for delivery'), style: Theme.of(context).textTheme.titleLarge),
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
          return Text(ar ? 'مدة الطريق من المطعم حوالي $minutes دقيقة' : 'Drive from the restaurant: about $minutes min');
        }),
      ])),
      Image.asset('assets/brand/delivery_bag.png', width: 84, height: 94, excludeFromSemantics: true),
    ])));
  }
}
