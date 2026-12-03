import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/di/service_locator.dart';
import '../domain/order_repository.dart';
import 'order_tracking.dart';
import 'restaurant_review.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/routing/app_routes.dart';
import '../../address/domain/entities/address.dart';
import '../domain/customer_order.dart';

class OrderDetailsPage extends StatefulWidget {
  const OrderDetailsPage(this.order, {this.confirmed = false, this.requestedAddress, super.key});
  final CustomerOrder order;
  final bool confirmed;
  final Address? requestedAddress;

  @override
  State<OrderDetailsPage> createState() => _OrderDetailsPageState();
}

class _OrderDetailsPageState extends State<OrderDetailsPage> {
  late CustomerOrder order = widget.order;
  bool _loading = false;
  Timer? _timer;
  DateTime? _observedReady;
  @override
  void initState() {
    super.initState();
    if (order.status != 5 && order.status != 6) {
      _timer = Timer.periodic(const Duration(seconds: 35), (_) {
        if (ModalRoute.of(context)?.isCurrent == true &&
            WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
          _refresh(silent: true);
        }
      });
    }
  }
  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
  Future<void> _refresh({bool silent = false}) async {
    if (_loading) return;
    _loading = true;
    try {
      final get = sl<GetMyOrdersUseCase>();
      for (var page = 1; mounted; page++) {
        final result = await get(page, null);
        if (!mounted) return;
        final updated = result.items.where((entry) => entry.id == order.id).firstOrNull;
        if (updated != null) {
          if (updated.status == 3 && order.status != null && order.status! < 3) {
            _observedReady = DateTime.now();
          }
          if (updated.status == 5 || updated.status == 6) _timer?.cancel();
          setState(() => order = updated);
          return;
        }
        if (!result.hasNextPage || result.items.isEmpty) break;
      }
      throw StateError('Order unavailable');
    } catch (_) {
      if (mounted && !silent) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).cart.loadFailed)));
    } finally {
      _loading = false;
    }
  }
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final copy = l.orders;
    final ar = copy.ar;
    final title = (ar ? order.storeNameAr : order.storeNameEn) ??
        order.storeNameAr ?? order.storeNameEn;
    final address = widget.requestedAddress;
    final confirmed = widget.confirmed;
    final date = order.createdDateTime?.toLocal();
    String amount(num? price) => price == null ? copy.unknown : l.cart.amount(price);
    return Scaffold(
      appBar: AppBar(title: Text(confirmed ? copy.success : copy.receipt), actions: [IconButton(tooltip: l.cart.retry, onPressed: _refresh, icon: const Icon(Icons.refresh))]),
      body: SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: [
        if (confirmed) Icon(Icons.check_circle, size: 48, color: Theme.of(context).colorScheme.primary),
        if (title != null) Text(title, style: Theme.of(context).textTheme.headlineSmall),
        SelectableText(copy.id(order.id)),
        OrderTracking(order, observedReady: _observedReady),
        if (date != null) Text(MaterialLocalizations.of(context).formatFullDate(date)),
        ListTile(contentPadding: EdgeInsets.zero, title: Text(copy.method), subtitle: Text(copy.methodCode(order.orderType))),
        if (address != null) ...[
          Text(copy.requestedAddress),
          Text([address.title, address.city, address.district, address.details].where((s) => s.isNotEmpty).join(' · ')),
          if (order.addressId != address.id) Text(copy.unconfirmedAddress),
        ],
        if (order.addressId != null && order.addressId != address?.id)
          ListTile(title: Text(copy.address), subtitle: SelectableText(order.addressId!)),
        if (order.tableName != null || order.tableId != null)
          ListTile(title: Text(copy.table), subtitle: Text(order.tableName ?? order.tableId!)),
        if (order.notes?.isNotEmpty == true) ListTile(title: Text(l.cart.additionalDetails), subtitle: Text(order.notes!)),
        const Divider(),
        for (final item in order.items) _Line(item),
        const Divider(),
        for (final row in [
          (l.cart.subTotal, order.subTotal), (l.cart.deliveryShipping, order.deliveryFee),
          (l.cart.total, order.totalAmount),
        ]) ListTile(contentPadding: EdgeInsets.zero, title: Text(row.$1), subtitle: Text(amount(row.$2))),
        if (order.status == 5 && order.storeId?.isNotEmpty == true)
          RestaurantReview(order.storeId!, key: ValueKey(order.id)),
        if (confirmed) FilledButton(
          onPressed: () => Navigator.pushReplacementNamed(context, AppRoutes.myOrders),
          child: Text(copy.myOrders),
        ),
      ])),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.item);
  final OrderLine item;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final ar = l.orders.ar;
    String? name(String? a, String? e) => (ar ? a : e) ?? a ?? e;
    final option = name(item.optionNameAr, item.optionNameEn) ?? item.menuItemOptionId;
    return ListTile(contentPadding: EdgeInsets.zero,
      title: Text('${l.orders.count(item.quantity)} × ${name(item.nameAr, item.nameEn) ?? item.menuItemId ?? l.orders.unknown}'),
      subtitle: Text([
        if (item.unitPrice != null) '${l.cart.unitPrice} · ${l.cart.amount(item.unitPrice!)}',
        if (option != null) [option, if (item.optionPrice != null) l.cart.amount(item.optionPrice!)].join(' · '),
        for (final addon in item.addons)
          [name(addon.nameAr, addon.nameEn) ?? addon.id ?? l.cart.addons, if (addon.price != null) l.cart.amount(addon.price!)].join(' · '),
        if (item.lineTotal != null) '${l.cart.lineTotal} · ${l.cart.amount(item.lineTotal!)}',
      ].join('\n')),
    );
  }
}
