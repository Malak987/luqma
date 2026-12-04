import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/network/api_constants.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../../core/widgets/brand_header_surface.dart';
import '../../cart/domain/entities/cart.dart';
import '../../catalog/domain/entities/store.dart';
import '../../catalog/domain/queries/menu_item_query.dart';
import '../../catalog/domain/usecases/get_menu_items_use_case.dart';
import '../../catalog/domain/usecases/get_store_details_use_case.dart';
import 'table_picker.dart';
import '../../../core/di/service_locator.dart';
import '../domain/order_repository.dart';
import 'order_tracking.dart';
import 'restaurant_review.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/routing/app_routes.dart';
import '../../address/domain/entities/address.dart';
import '../domain/customer_order.dart';

class OrderDetailsPage extends StatefulWidget {
  const OrderDetailsPage(this.order, {this.confirmed = false, this.requestedAddress, this.selectedTable, this.reviewedCart, super.key});
  final CustomerOrder order;
  final bool confirmed;
  final Address? requestedAddress;
  final RestaurantTable? selectedTable;
  final Cart? reviewedCart;

  @override
  State<OrderDetailsPage> createState() => _OrderDetailsPageState();
}

class _OrderDetailsPageState extends State<OrderDetailsPage> {
  late CustomerOrder order = widget.order;
  late final Future<Store?> _store = _loadStore();
  final _catalogImages = <String, String>{};
  Set<String> _requestedImages = const {};
  bool _loading = false;

  Future<Store?> _loadStore() async {
    final id = order.storeId;
    if (id == null || !sl.isRegistered<GetStoreDetailsUseCase>()) return null;
    return (await sl<GetStoreDetailsUseCase>()(id)).store;
  }

  Future<void> _loadImages() async {
    final storeId = order.storeId;
    if (storeId == null || !sl.isRegistered<GetMenuItemsUseCase>()) return;
    final missing = {
      for (final item in order.items)
        if (item.menuItemId != null && _imageFor(item) == null)
          item.menuItemId!.toLowerCase(),
    };
    if (missing.isEmpty || _requestedImages.containsAll(missing)) return;
    _requestedImages = {...missing};
    try {
      final getItems = sl<GetMenuItemsUseCase>();
      for (var page = 1; mounted && page <= 200 && missing.isNotEmpty; page++) {
        final result = await getItems(MenuItemQuery(storeId: storeId, pageNumber: page, pageSize: 20));
        if (!mounted || order.storeId != storeId) return;
        setState(() {
          for (final item in result.items) {
            final id = item.id.toLowerCase();
            if (item.imageUrl.isNotEmpty && missing.remove(id)) {
              _catalogImages[id] = item.imageUrl;
            }
          }
        });
        if (!result.hasNextPage || result.items.isEmpty) break;
      }
    } catch (_) {
      // Historical items can be missing from the current catalog.
    }
  }

  String? _imageFor(OrderLine item) {
    if (item.imageUrl != null) return item.imageUrl;
    final id = item.menuItemId?.toLowerCase();
    if (id == null) return null;
    for (final line in widget.reviewedCart?.items ?? const []) {
      if (line.menuItemId.toLowerCase() == id && line.imageUrl?.isNotEmpty == true) {
        return line.imageUrl;
      }
    }
    return _catalogImages[id];
  }

  Timer? _timer;
  DateTime? _observedReady;
  @override
  void initState() {
    super.initState();
    unawaited(_loadImages());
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
          unawaited(_loadImages());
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
    final theme = Theme.of(context);
    final plate = order.driver;
    final table = widget.selectedTable;
    return Scaffold(
      body: ListView(padding: EdgeInsets.zero, children: [
        BrandHeaderSurface(child: SafeArea(bottom: false, child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
          child: Column(children: [
            Row(children: [
              const BackButton(color: Colors.white),
              Expanded(child: Image.asset(ar ? 'assets/brand/luqma_dark.png' :
                  'assets/brand/luqma_en_cream.png', height: 44)),
              IconButton(tooltip: l.cart.retry, onPressed: _refresh,
                  color: Colors.white, icon: const Icon(Icons.refresh)),
            ]),
            Text(ar ? 'تتبّع الطلب' : 'Track order',
                style: theme.textTheme.headlineSmall?.copyWith(color: Colors.white)),
            if (confirmed) Text(copy.success, style: const TextStyle(color: Colors.white)),
          ]),
        ))),
        Padding(padding: const EdgeInsets.all(14), child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(child: ListTile(
              leading: Icon(order.orderType == 2 ? Icons.delivery_dining :
                  order.orderType == 1 ? Icons.table_restaurant : Icons.shopping_bag_outlined),
              title: Text(copy.methodCode(order.orderType)),
              subtitle: SelectableText(copy.id(order.id)),
              trailing: IconButton(
                tooltip: copy.ar ? 'نسخ رقم الطلب' : 'Copy order ID',
                icon: const Icon(Icons.copy),
                onPressed: () => Clipboard.setData(ClipboardData(text: order.id)),
              ),
            )),
            OrderTracking(order, observedReady: _observedReady),
            FutureBuilder<Store?>(future: _store, builder: (context, snapshot) {
              final store = snapshot.data;
              return Card(child: ListTile(
                leading: _OrderPhoto(url: store?.iconUrl, icon: Icons.storefront),
                title: Text(title ?? (ar ? store?.nameAr : store?.nameEn) ?? copy.unknown),
                subtitle: store?.address == null ? null : Text(store!.address!, maxLines: 2, overflow: TextOverflow.ellipsis),
                trailing: store?.coverImageUrl == null ? null :
                    _OrderPhoto(url: store!.coverImageUrl, icon: Icons.storefront),
              ));
            }),
            OrderProgressMap(order),
            if (order.orderType == 2 && plate != null) _DriverCard(plate),
            if (order.orderType == 1 && (order.tableName != null || order.tableId != null))
              Card(child: ListTile(
                leading: SizedBox(width: 68, height: 42, child: TableSeating(
                  capacity: order.tableCapacity ?? (table?.id == order.tableId ? table?.capacity : null),
                  color: theme.colorScheme.primary)),
                title: Text(copy.table),
                subtitle: Text(order.tableName ??
                    (table?.id == order.tableId ? table?.name : null) ?? order.tableId ?? copy.unknown),
              )),
            Card(child: ExpansionTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: Text(copy.receipt),
              subtitle: date == null ? null : Text(MaterialLocalizations.of(context).formatFullDate(date)),
              initiallyExpanded: true,
              childrenPadding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                if (address != null) ...[
                  Text(copy.requestedAddress),
                  Text([address.title, address.city, address.district, address.details]
                      .where((s) => s.isNotEmpty).join(' · ')),
                  if (order.addressId != address.id) Text(copy.unconfirmedAddress),
                ],
                if (order.addressId != null && order.addressId != address?.id)
                  ListTile(title: Text(copy.address), subtitle: SelectableText(order.addressId!)),
                if (order.notes?.isNotEmpty == true)
                  ListTile(title: Text(l.cart.additionalDetails), subtitle: Text(order.notes!)),
                for (final item in order.items) _Line(item, imageUrl: _imageFor(item)),
                const Divider(),
                for (final row in [
                  (l.cart.subTotal, order.subTotal), (l.cart.deliveryShipping, order.deliveryFee),
                  (l.cart.total, order.totalAmount),
                ]) ListTile(contentPadding: EdgeInsets.zero, title: Text(row.$1),
                  trailing: Text(amount(row.$2))),
              ],
            )),
            if (order.status == 5 && order.storeId?.isNotEmpty == true)
              RestaurantReview(order.storeId!, key: ValueKey(order.id)),
            if (confirmed) FilledButton(
              onPressed: () => Navigator.pushReplacementNamed(context, AppRoutes.myOrders),
              child: Text(copy.myOrders),
            ),
          ],
        )),
      ]),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.item, {this.imageUrl});
  final String? imageUrl;
  final OrderLine item;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final ar = l.orders.ar;
    String? name(String? a, String? e) => (ar ? a : e) ?? a ?? e;
    final option = name(item.optionNameAr, item.optionNameEn) ?? item.menuItemOptionId;
    return ListTile(contentPadding: EdgeInsets.zero,
      leading: _OrderPhoto(url: imageUrl, icon: Icons.restaurant),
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

class _OrderPhoto extends StatelessWidget {
  const _OrderPhoto({required this.url, required this.icon});
  final String? url;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final parsed = Uri.tryParse(url ?? '');
    final resolved = parsed == null || parsed.path.isEmpty
        ? null : Uri.parse(ApiConstants.baseUrl).resolveUri(parsed).toString();
    return ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: SizedBox.square(dimension: 48, child: AppNetworkImage(
      url: resolved,
      placeholder: ColoredBox(color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: Icon(icon, size: 22)),
    )),
    );
  }
}

class _DriverCard extends StatelessWidget {
  const _DriverCard(this.driver);
  final OrderDriver driver;

  @override
  Widget build(BuildContext context) {
    final ar = AppLocalizations.of(context).orders.ar;
    final colors = Theme.of(context).colorScheme;
    final phone = driver.phone;
    final plate = driver.plate;
    final digits = plate == null ? null : RegExp(r'[0-9٠-٩۰-۹]+').firstMatch(plate)?.group(0);
    final letters = digits == null ? null : plate!.replaceFirst(digits, '').trim();
    return Card(child: Padding(padding: const EdgeInsets.all(12), child: Row(children: [
      CircleAvatar(child: Icon(Icons.delivery_dining, color: colors.primary)),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(driver.name ?? (ar ? 'مندوب التوصيل' : 'Delivery driver'),
            style: Theme.of(context).textTheme.titleSmall),
        if (phone != null) Text(phone, textDirection: TextDirection.ltr),
      ])),
      if (phone != null) IconButton(
        tooltip: ar ? 'الاتصال بالمندوب' : 'Call driver',
        onPressed: () async {
          var opened = false;
          try { opened = await launchUrl(Uri(scheme: 'tel', path: phone)); } catch (_) {}
          if (!opened && context.mounted) ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(ar ? 'تعذّر فتح الاتصال' : 'Could not open the dialer')));
        },
        icon: const Icon(Icons.call_outlined),
      ),
      if (plate != null) Flexible(child: Container(
        constraints: const BoxConstraints(minWidth: 64, maxWidth: 116),
        decoration: BoxDecoration(color: const Color(0xfffaf7ef),
          border: Border.all(color: const Color(0xff4684ab)), borderRadius: BorderRadius.circular(7)),
        clipBehavior: Clip.antiAlias,
        child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const ColoredBox(color: Color(0xff246086), child: Text('EGYPT · مصر',
            textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 10))),
          Padding(padding: const EdgeInsets.all(4), child: Text(
            letters != null && letters.isNotEmpty ? '$letters\n$digits' : plate,
            textAlign: TextAlign.center, style: const TextStyle(color: Color(0xff1c2630), fontWeight: FontWeight.bold))),
        ]),
      )),
    ])));
  }
}
