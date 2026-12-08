import 'package:flutter/widgets.dart';

import '../../features/catalog/domain/entities/menu_item.dart';
import '../../features/catalog/domain/queries/catalog_identifiers.dart';
import '../../features/catalog/domain/repositories/store_details_repository.dart';
import '../../features/orders/domain/customer_order.dart';
import '../routing/app_routes.dart';
import '../routing/catalog_route_arguments.dart';

enum NotificationDestinationKind { home, order, restaurant, product }

typedef NotificationDestination = ({
  NotificationDestinationKind kind,
  String? orderId,
  String? restaurantId,
  String? productId,
  bool isLegacyOrder,
});

const notificationHome = (
  kind: NotificationDestinationKind.home,
  orderId: null,
  restaurantId: null,
  productId: null,
  isLegacyOrder: false,
);

String? _readId(Object? value) => value is String && isCatalogId(value)
    ? value.toLowerCase()
    : null;

/// Unversioned order-like messages need proof of ownership before their
/// notification text can be presented by Flutter, even if parsing fails.
bool isUnversionedOrderNotification(Map<String, dynamic> data) =>
    !data.containsKey('version') &&
    (data.containsKey('orderId') || data.containsKey('status'));

NotificationDestination? _parseLegacyOrder(Map<String, dynamic> data) {
  if (!isUnversionedOrderNotification(data)) return null;
  final type = data['type'];
  if (data.length != 3 || !data.containsKey('orderId') ||
      !data.containsKey('status') || type is! String || type.trim().isEmpty ||
      const {'general', 'restaurant_offer', 'restaurant_new', 'product_offer'}
          .contains(type.trim().toLowerCase())) {
    return null;
  }
  final orderId = _readId(data['orderId']);
  if (orderId == null || !_isLegacyOrderStatus(data['status'])) return null;
  return (kind: NotificationDestinationKind.order, orderId: orderId,
    restaurantId: null, productId: null, isLegacyOrder: true);
}

bool _isLegacyOrderStatus(Object? value) {
  // CustomerOrder.status uses 0 through 6. FCM custom data normally carries
  // those codes as strings. Also recognize the known order lifecycle names.
  if (value is int) return value >= 0 && value <= 6;
  if (value is! String) return false;
  return const {
    '0', '1', '2', '3', '4', '5', '6',
    'pending', 'confirmed', 'preparing', 'ready', 'on the way', 'ontheway',
    'out_for_delivery', 'outfordelivery', 'delivering', 'delivered',
    'cancelled', 'canceled',
  }.contains(value.trim().toLowerCase());
}

/// This is the Android client contract. Routes and URLs in FCM data are ignored.
NotificationDestination? parseNotificationDestination(
  Map<String, dynamic> data,
  String owner,
) {
  final recipient = _readId(data['recipientUserId']);
  if (data.containsKey('recipientUserId') && recipient != owner.toLowerCase()) {
    return null;
  }
  if (!data.containsKey('version')) {
    final legacy = _parseLegacyOrder(data);
    if (legacy != null) return legacy;
  }
  if (data['version'] != '1' || recipient == null) {
    return notificationHome;
  }

  final orderId = _readId(data['orderId']);
  final restaurantId = _readId(data['restaurantId']);
  final productId = _readId(data['productId']);
  final type = data['type'];
  return switch (type) {
    'order_status' || 'order_accepted' || 'order_preparing' ||
    'order_delivering' || 'order_delivered' when orderId != null =>
      (kind: NotificationDestinationKind.order, orderId: orderId,
        restaurantId: null, productId: null, isLegacyOrder: false),
    'restaurant_offer' || 'restaurant_new' when restaurantId != null =>
      (kind: NotificationDestinationKind.restaurant, orderId: null,
        restaurantId: restaurantId, productId: null, isLegacyOrder: false),
    'product_offer' when restaurantId != null && productId != null =>
      (kind: NotificationDestinationKind.product, orderId: null,
        restaurantId: restaurantId, productId: productId, isLegacyOrder: false),
    _ => notificationHome,
  };
}

/// Resolves only allowlisted destinations using the application's data sources.
class NotificationDestinationResolver {
  const NotificationDestinationResolver({
    required this.getMyOrders,
    required this.getStore,
    required this.findProduct,
  });

  final Future<OrdersPage> Function(int page) getMyOrders;
  final Future<StoreDetailsSnapshot> Function(String id) getStore;
  final Future<MenuItem?> Function(String itemId, String storeId) findProduct;

  Future<RouteSettings?> resolve(
    NotificationDestination destination,
    String owner,
    bool Function() isCurrent,
  ) async {
    if (!isCurrent()) return null;
    switch (destination.kind) {
      case NotificationDestinationKind.home:
        return null;
      case NotificationDestinationKind.order:
        final order = await _findOrder(destination.orderId!, owner, isCurrent);
        return order == null
            ? const RouteSettings(name: AppRoutes.myOrders)
            : RouteSettings(name: AppRoutes.orderDetails, arguments: order);
      case NotificationDestinationKind.restaurant:
      case NotificationDestinationKind.product:
        final storeId = destination.restaurantId!;
        final store = (await getStore(storeId)).store;
        if (!isCurrent() || !store.isActive || store.id.toLowerCase() != storeId) {
          return null;
        }
        final itemId = destination.productId;
        final item = itemId == null ? null : await findProduct(itemId, storeId);
        if (!isCurrent() || (itemId != null && (item == null || !item.isActive ||
            item.id.toLowerCase() != itemId))) {
          return null;
        }
        final args = StoreDetailsArguments(store: store, initialItem: item);
        if (!args.isValid) return null;
        return RouteSettings(name: AppRoutes.storeDetails, arguments: args);
    }
  }

  Future<CustomerOrder?> _findOrder(
    String id,
    String owner,
    bool Function() isCurrent,
  ) async {
    final seen = <String>{};
    for (var page = 1; page <= 200; page++) {
      if (!isCurrent()) return null;
      final result = await getMyOrders(page);
      if (!isCurrent() || result.pageNumber != page) return null;
      final previousCount = seen.length;
      for (final order in result.items) {
        final key = order.id.toLowerCase();
        if (key == id) {
          final customer = order.userId?.trim().toLowerCase();
          return customer == null || customer == owner ? order : null;
        }
        seen.add(key);
      }
      if (!result.hasNextPage || seen.length == previousCount) return null;
    }
    return null;
  }
}
