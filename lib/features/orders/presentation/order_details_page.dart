import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import '../../../core/map/maplibre_config.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/network/api_constants.dart';
import '../../../core/utils/untrusted_resource.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../../core/widgets/brand_header_surface.dart';
import '../../cart/domain/entities/cart.dart';
import '../../catalog/domain/entities/store.dart';
import '../../catalog/domain/queries/menu_item_query.dart';
import '../../catalog/domain/usecases/get_menu_items_use_case.dart';
import '../../catalog/domain/usecases/get_store_details_use_case.dart';
import 'table_picker.dart';
import 'order_tracking_cubit.dart';
import '../../../core/widgets/app_content_width.dart';
import 'tracking_surface.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/di/service_locator.dart';
import '../../../core/notifications/push_notifications_service.dart';
import '../domain/order_repository.dart';
import '../domain/insta_pay_payment.dart';
import '../domain/payment_method.dart';
import 'insta_pay_eligibility.dart';
import 'insta_pay_payment_panel.dart';
import 'order_tracking.dart';
import 'restaurant_review.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/routing/app_routes.dart';
import '../../address/domain/entities/address.dart';
import '../../address/domain/usecases/get_my_addresses_use_case.dart';
import '../domain/customer_order.dart';

class OrderDetailsPage extends StatefulWidget {
  const OrderDetailsPage(this.order, {this.confirmed = false, this.openInstaPayOnArrival = false, this.requestedAddress, this.selectedTable, this.reviewedCart, super.key});
  final CustomerOrder order;
  final bool confirmed;
  final bool openInstaPayOnArrival;
  final Address? requestedAddress;
  final RestaurantTable? selectedTable;
  final Cart? reviewedCart;

  @override
  State<OrderDetailsPage> createState() => _OrderDetailsPageState();
}

class _OrderDetailsPageState extends State<OrderDetailsPage>
    with WidgetsBindingObserver {
  late final _tracking = OrderTrackingCubit(() => sl<GetMyOrdersUseCase>(), widget.order);
  CustomerOrder get order => _tracking.state.order;
  late final Future<Store?> _store = _loadStore();
  final _catalogImages = ValueNotifier<Map<String, String>>(const {});
  Set<String> _requestedImages = const {};
  Timer? _timer;
  StreamSubscription<void>? _pushUpdates;
  bool _receiptOpen = false;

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
        final found = <String, String>{};
        for (final item in result.items) {
          final id = item.id.toLowerCase();
          if (item.imageUrl.isNotEmpty && missing.remove(id)) {
            found[id] = item.imageUrl;
          }
        }
        if (found.isNotEmpty) {
          _catalogImages.value = {..._catalogImages.value, ...found};
        }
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
    return _catalogImages.value[id];
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadImages());
    if (order.status != 5 && order.status != 6) {
      _timer = Timer.periodic(const Duration(seconds: 10), (_) => _refreshIfVisible());
      if (sl.isRegistered<PushNotificationsService>()) {
        _pushUpdates = sl<PushNotificationsService>().foregroundUpdates.listen(
          (_) => _refreshIfVisible(),
        );
      }
    }
  }

  void _refreshIfVisible() {
    if (mounted && ModalRoute.of(context)?.isCurrent == true && TickerMode.of(context) &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      unawaited(_refresh(silent: true));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        order.paymentMethod == PaymentMethod.instaPay &&
        order.status != 5 &&
        order.status != 6) {
      _refreshIfVisible();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_pushUpdates?.cancel());
    _timer?.cancel();
    _catalogImages.dispose();
    unawaited(_tracking.close());
    super.dispose();
  }

  Future<void> _refresh({bool silent = false}) async {
    final refreshed = await _tracking.refresh();
    if (!mounted) return;
    if (!refreshed) {
      if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).cart.loadFailed)),
        );
      }
      return;
    }
    if (order.status == 5 || order.status == 6) {
      _timer?.cancel();
      unawaited(_pushUpdates?.cancel());
    }
    unawaited(_loadImages());
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final ar = l.orders.ar;
    final theme = Theme.of(context);
    final colors = theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;

    return BlocProvider.value(
      value: _tracking,
      child: Scaffold(
        backgroundColor: colors.primary,
        body: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: SafeArea(
            bottom: false,
            child: ColoredBox(
              color: colors.background,
              child: AppContentWidth(child: RefreshIndicator(
                onRefresh: () => _refresh(),
                child: ListView(
                  padding: EdgeInsets.zero,
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                BrandHeaderSurface(child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 34),
                  child: Column(children: [
                    Row(children: [
                      _HeaderAction(icon: Icons.arrow_back, label: MaterialLocalizations.of(context).backButtonTooltip,
                          onPressed: () => Navigator.maybePop(context)),
                      Expanded(child: Image.asset(ar ? 'assets/brand/luqma_dark.png' :
                          'assets/brand/luqma_en_cream.png', height: 54)),
                      _HeaderAction(icon: Icons.refresh_rounded,
                          label: ar ? 'تحديث حالة الطلب' : 'Refresh order status', onPressed: _refresh),
                    ]),
                    Text(ar ? 'تتبّع الطلب' : 'Track order',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: Colors.white, fontWeight: FontWeight.w800)),
                    Text(ar ? 'تابع حالة طلبك خطوة بخطوة' : 'Follow your order step by step',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(color: const Color(0xfff6e6d2))),
                  ]),
                )),
                Transform.translate(
                  offset: const Offset(0, -18),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: TrackingSurface(
                      color: colors.background, radius: 24, padding: const EdgeInsets.all(10),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        _OrderReference(order: widget.order),
                        const SizedBox(height: 10),
                        BlocSelector<OrderTrackingCubit, OrderTrackingSnapshot,
                            (int?, int?, String?, String?, DateTime?)>(
                          selector: (state) => (state.order.status, state.order.orderType,
                            state.order.storeId, state.order.addressId, state.observedReady),
                          builder: (context, value) => OrderTracking(status: value.$1, orderType: value.$2,
                            storeId: value.$3, addressId: value.$4, observedReady: value.$5),
                        ),
                        const SizedBox(height: 10),
                        _StoreBanner(order: widget.order, store: _store),
                        const SizedBox(height: 10),
                        BlocSelector<OrderTrackingCubit, OrderTrackingSnapshot,
                            (PaymentMethod?, InstaPayPayment?, bool, String?, bool)>(
                          selector: (state) {
                            final receipt = state.order;
                            final status = receipt.status;
                            final sameStore = receipt.storeId?.toLowerCase() ==
                                widget.order.storeId?.toLowerCase();
                            final name = ar
                                ? receipt.storeNameAr ?? receipt.storeNameEn
                                : receipt.storeNameEn ?? receipt.storeNameAr;
                            final method = receipt.paymentMethod ?? widget.order.paymentMethod;
                            final isInstaPay = method == PaymentMethod.instaPay;
                            final payment = isInstaPay && sameStore
                                ? receipt.validInstaPayPayment ??
                                    widget.order.validInstaPayPayment
                                : null;
                            return (
                              method,
                              payment,
                              status == 0,
                              name,
                              widget.openInstaPayOnArrival && state.refreshCount == 0,
                            );
                          },
                          builder: (context, value) {
                            final (method, payment, canPay, name, autoOpen) = value;
                            if (method != PaymentMethod.instaPay) {
                              return const SizedBox.shrink();
                            }
                            if (payment == null) {
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: TrackingSurface(
                                  child: Text(
                                    AppLocalizations.of(context).orders.instaPayUnavailable,
                                    style: Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ),
                              );
                            }
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: InstaPayPaymentPanel(
                                beforeOpen: () => ensureOrderEligible(context, instaPay: true),
                                storeName: name,
                                payment: payment,
                                canPay: canPay,
                                autoOpen: autoOpen,
                              ),
                            );
                          },
                        ),
                        BlocSelector<OrderTrackingCubit, OrderTrackingSnapshot, (int?, int?)>(
                          selector: (state) => (state.order.status, state.order.orderType),
                          builder: (context, value) => OrderProgressPanel(status: value.$1, orderType: value.$2),
                        ),
                        BlocSelector<OrderTrackingCubit, OrderTrackingSnapshot, OrderDriver?>(
                          selector: (state) => state.order.orderType == 2 ? state.order.driver : null,
                          builder: (context, driver) => driver == null ? const SizedBox.shrink() :
                            Padding(padding: const EdgeInsets.only(top: 10), child: _DriverCard(driver)),
                        ),
                        BlocSelector<OrderTrackingCubit, OrderTrackingSnapshot, (String?, String?, int?)>(
                          selector: (state) => state.order.orderType == 1
                              ? (state.order.tableId, state.order.tableName, state.order.tableCapacity)
                              : (null, null, null),
                          builder: (context, tableData) {
                            final (id, name, capacity) = tableData;
                            if (id == null && name == null) return const SizedBox.shrink();
                            final selected = widget.selectedTable?.id == id ? widget.selectedTable : null;
                            return Padding(padding: const EdgeInsets.only(top: 10),
                              child: TrackingSurface(child: ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: SizedBox(width: 68, height: 42, child: TableSeating(
                                  capacity: capacity ?? selected?.capacity, color: colors.link)),
                                title: Text(l.orders.table),
                                subtitle: Text(name ?? selected?.name ?? id ?? l.orders.unknown),
                              )),
                            );
                          },
                        ),
                        const SizedBox(height: 10),
                        TrackingSurface(
                          padding: EdgeInsets.zero,
                          child: ListTile(
                            leading: const Icon(Icons.receipt_long_outlined),
                            title: Text(l.orders.receipt),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: _openReceipt,
                          ),
                        ),
                        BlocSelector<OrderTrackingCubit, OrderTrackingSnapshot, String?>(
                          selector: (state) => state.order.status == 5 ? state.order.storeId : null,
                          builder: (context, storeId) => storeId == null || storeId.isEmpty
                              ? const SizedBox.shrink()
                              : RestaurantReview(storeId, key: ValueKey(widget.order.id)),
                        ),
                        if (widget.confirmed) Padding(padding: const EdgeInsets.only(top: 8),
                          child: FilledButton(
                            onPressed: () => Navigator.pushReplacementNamed(context, AppRoutes.myOrders),
                            child: Text(l.orders.myOrders),
                          )),
                      ]),
                    ),
                  ),
                ),
              ]))),
            ),
          ),
        ),
      ),
    );
  }

  Future<Address?> _receiptAddress(CustomerOrder receipt) async {
    final id = receipt.addressId;
    if (id == null) return null;
    if (widget.requestedAddress?.id.toLowerCase() == id.toLowerCase()) {
      return widget.requestedAddress;
    }
    try {
      final addresses = await sl<GetMyAddressesUseCase>()();
      return addresses.where((address) => address.id.toLowerCase() == id.toLowerCase()).firstOrNull;
    } catch (_) {
      return null;
    }
  }

  Future<void> _openReceipt() async {
    if (_receiptOpen) return;
    _receiptOpen = true;
    final receipt = order;
    final address = _receiptAddress(receipt);
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        constraints: const BoxConstraints(maxWidth: 680),
        builder: (_) => FractionallySizedBox(
          heightFactor: .85,
          child: _OrderReceipt(
            order: receipt,
            requestedAddress: widget.requestedAddress,
            resolvedAddress: address,
            images: _catalogImages,
            imageFor: _imageFor,
          ),
        ),
      );
    } finally {
      _receiptOpen = false;
    }
  }
}

class _OrderReceipt extends StatelessWidget {
  const _OrderReceipt({
    required this.order,
    required this.requestedAddress,
    required this.resolvedAddress,
    required this.images,
    required this.imageFor,
  });

  final CustomerOrder order;
  final Address? requestedAddress;
  final Future<Address?> resolvedAddress;
  final ValueNotifier<Map<String, String>> images;
  final String? Function(OrderLine item) imageFor;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final material = MaterialLocalizations.of(context);
    final theme = Theme.of(context);
    final address = requestedAddress;
    final date = order.createdDateTime?.toLocal();

    return SafeArea(
      top: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 8, 8),
            child: Row(children: [
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.orders.receipt, style: theme.textTheme.titleLarge),
                  if (date != null) Text(material.formatFullDate(date), style: theme.textTheme.bodySmall),
                ],
              )),
              IconButton(
                tooltip: material.closeButtonTooltip,
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ]),
          ),
          const Divider(height: 1),
          Expanded(child: ListView(
            primary: false,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              if (address != null) ...[
                _ReceiptText(
                  label: l.orders.requestedAddress,
                  value: [address.title, address.city, address.district, address.details]
                      .where((value) => value.isNotEmpty).join(' · '),
                ),
                if (order.addressId != address.id) Text(l.orders.unconfirmedAddress),
              ],
              if (order.addressId != null)
                FutureBuilder<Address?>(
                  future: resolvedAddress,
                  builder: (context, snapshot) {
                    final saved = snapshot.data;
                    if (saved == null) {
                      return snapshot.connectionState == ConnectionState.done
                          ? _ReceiptText(label: l.orders.address, value: l.orders.unknown)
                          : const LinearProgressIndicator();
                    }
                    final mapUri = Uri.https('www.google.com', '/maps/search/', {
                      'api': '1', 'query': '${saved.latitude},${saved.longitude}',
                    });
                    final valid = saved.latitude.abs() <= 90 &&
                        saved.longitude.abs() <= 180 &&
                        (saved.latitude != 0 || saved.longitude != 0);
                    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.map_outlined),
                        title: Text(l.orders.address),
                        subtitle: Text([saved.title, saved.city, saved.district, saved.details]
                            .where((value) => value.isNotEmpty).join(' · ')),
                        onTap: valid
                            ? () => launchUrl(mapUri, mode: LaunchMode.externalApplication)
                            : null,
                      ),
                      if (valid) _ReceiptMap(address: saved),
                    ]);
                  },
                ),
              if (order.tableName?.trim().isNotEmpty == true)
                _ReceiptText(label: l.orders.methodCode(order.orderType), value: order.tableName!),
              if (order.notes?.isNotEmpty == true)
                _ReceiptText(label: l.cart.additionalDetails, value: order.notes!),
              _ReceiptText(
                label: l.orders.paymentMethod,
                value: switch (order.paymentMethod) {
                  PaymentMethod.cash => l.orders.cashOnDelivery,
                  PaymentMethod.instaPay => l.orders.instaPay,
                  null => l.orders.unknownPaymentMethod,
                },
              ),
              for (final item in order.items)
                ValueListenableBuilder<Map<String, String>>(
                  valueListenable: images,
                  builder: (context, _, __) => _Line(item, imageUrl: imageFor(item)),
                ),
              const Divider(),
              for (final (label, amount) in [
                (l.cart.subTotal, order.subTotal),
                (l.cart.deliveryShipping, order.deliveryFee),
                if (order.discountAmount case final discount? when discount > 0)
                  (l.offers.confirmedDiscount, -discount),
                if (order.taxAmount case final tax? when tax > 0)
                  (l.offers.tax, tax),
                (l.cart.total, order.totalAmount),
              ]) Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: Text(label)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(amount == null ? l.orders.unknown : l.cart.amount(amount),
                    textAlign: TextAlign.end, style: theme.textTheme.titleSmall)),
                ]),
              ),
            ],
          )),
        ],
      ),
    );
  }
}

class _HeaderAction extends StatelessWidget {
  const _HeaderAction({required this.icon, required this.label, required this.onPressed});
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton.filled(
    style: IconButton.styleFrom(backgroundColor: const Color(0xfff6f1e7),
      foregroundColor: const Color(0xff7b1e28)),
    onPressed: onPressed, tooltip: label, icon: Icon(icon),
  );
}

class _OrderReference extends StatelessWidget {
  const _OrderReference({required this.order});
  final CustomerOrder order;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    return TrackingSurface(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      radius: 22,
      child: Row(children: [
        Icon(order.orderType == 2 ? Icons.delivery_dining :
            order.orderType == 1 ? Icons.table_restaurant : Icons.shopping_bag_outlined,
          color: colors.link, size: 20),
        const SizedBox(width: 6),
        Flexible(child: Text(l.orders.methodCode(order.orderType),
          style: theme.textTheme.labelLarge?.copyWith(color: colors.headingText))),
        const SizedBox(width: 8),
        SizedBox(height: 28, child: VerticalDivider(width: 1, color: colors.border)),
        const SizedBox(width: 8),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(l.orders.ar ? 'رقم الطلب' : 'Order ID', style: theme.textTheme.labelSmall),
          Text(order.id, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelLarge?.copyWith(color: colors.headingText)),
        ])),
        IconButton(
          tooltip: l.orders.ar ? 'نسخ رقم الطلب' : 'Copy order ID',
          color: colors.link, icon: const Icon(Icons.copy, size: 19),
          onPressed: () => Clipboard.setData(ClipboardData(text: order.id)),
        ),
      ]),
    );
  }
}

class _StoreBanner extends StatelessWidget {
  const _StoreBanner({required this.order, required this.store});
  final CustomerOrder order;
  final Future<Store?> store;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final ar = l.orders.ar;
    final name = (ar ? order.storeNameAr : order.storeNameEn) ?? order.storeNameAr ?? order.storeNameEn;
    return FutureBuilder<Store?>(future: store, builder: (context, result) {
      final store = result.data;
      final cuisines = store?.cuisines.map((item) => item.localizedName(ar)).whereType<String>().take(3).join(' · ');
      final cover = store?.coverImageUrl;
      return TrackingSurface(
        padding: EdgeInsets.zero,
        color: AppSemanticColors.light.primary,
        child: Stack(children: [
          if (cover != null) PositionedDirectional(
            top: 0, bottom: 0, end: 0, width: 138,
            child: ShaderMask(
              shaderCallback: (bounds) => LinearGradient(
                begin: AlignmentDirectional.centerStart.resolve(Directionality.of(context)),
                end: AlignmentDirectional.centerEnd.resolve(Directionality.of(context)),
                colors: const [Colors.transparent, Colors.white],
                stops: const [0, .82],
              ).createShader(bounds),
              blendMode: BlendMode.dstIn,
              child: AppNetworkImage(url: cover, placeholder: const SizedBox.shrink()),
            ),
          ),
          Padding(padding: EdgeInsetsDirectional.fromSTEB(12, 14, cover == null ? 12 : 80, 14),
            child: Row(children: [
              _OrderPhoto(url: store?.iconUrl, icon: Icons.storefront),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name ?? (ar ? store?.nameAr : store?.nameEn) ?? l.orders.unknown,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800, color: Colors.white)),
                if (cuisines?.isNotEmpty == true)
                  Text(cuisines!, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: const Color(0xfff6e6d2))),
              ])),
            ]),
          ),
        ]),
      );
    });
  }
}

class _ReceiptMap extends StatefulWidget {
  const _ReceiptMap({required this.address});
  final Address address;

  @override
  State<_ReceiptMap> createState() => _ReceiptMapState();
}

class _ReceiptMapState extends State<_ReceiptMap> {
  late final Future<String> _style =
      MapLibreConfig.loadStyleString(Theme.of(context).brightness);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FutureBuilder<String>(future: _style, builder: (context, snapshot) {
      final style = snapshot.data;
      if (style == null) return const SizedBox.shrink();
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(height: 136, child: Stack(fit: StackFit.expand, children: [
            IgnorePointer(child: MapLibreMap(
              styleString: style,
              initialCameraPosition: MapLibreConfig.cameraFor(
                LatLng(widget.address.latitude, widget.address.longitude), zoom: 16,
              ),
              compassEnabled: false,
              scrollGesturesEnabled: false,
              zoomGesturesEnabled: false,
              rotateGesturesEnabled: false,
              tiltGesturesEnabled: false,
            )),
            Align(child: Transform.translate(
              offset: const Offset(0, -14),
              child: Icon(Icons.location_on, size: 32, color: scheme.primary),
            )),
          ])),
        ),
        Text(MapLibreConfig.attribution, style: Theme.of(context).textTheme.labelSmall),
      ]);
    });
  }
}

class _ReceiptText extends StatelessWidget {
  const _ReceiptText({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(label, style: Theme.of(context).textTheme.titleSmall),
      InkWell(
        onLongPress: () => Clipboard.setData(ClipboardData(text: value)),
        child: Text(value),
      ),
    ]),
  );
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
    final metadata = [
      if (item.unitPrice != null) '${l.cart.unitPrice} · ${l.cart.amount(item.unitPrice!)}',
      if (option != null) [
        option, if (item.optionPrice != null) l.cart.amount(item.optionPrice!),
      ].join(' · '),
      for (final addon in item.addons)
        [name(addon.nameAr, addon.nameEn) ?? addon.id ?? l.cart.addons,
          if (addon.price != null) l.cart.amount(addon.price!)].join(' · '),
      if (item.lineTotal != null) '${l.cart.lineTotal} · ${l.cart.amount(item.lineTotal!)}',
    ];
    return Padding(padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _OrderPhoto(url: imageUrl, icon: Icons.restaurant),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${l.orders.count(item.quantity)} × ${name(item.nameAr, item.nameEn) ?? item.menuItemId ?? l.orders.unknown}',
              style: Theme.of(context).textTheme.titleSmall),
          for (final text in metadata) Text(text, style: Theme.of(context).textTheme.bodySmall),
        ])),
      ]),
    );
  }
}

class _OrderPhoto extends StatelessWidget {
  const _OrderPhoto({required this.url, required this.icon});
  final String? url;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final resolved = UntrustedResource.imageUrl(
      url,
      apiBase: Uri.parse(ApiConstants.baseUrl),
    );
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
    return TrackingSurface(child: Row(children: [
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
          final tel = UntrustedResource.dialUri(phone);
          try {
            opened = tel != null &&
                await launchUrl(tel, mode: LaunchMode.externalApplication);
          } catch (_) {}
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
    ]));
  }
}
