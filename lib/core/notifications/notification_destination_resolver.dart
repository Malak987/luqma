import 'package:flutter/widgets.dart';

import '../../features/catalog/domain/entities/menu_item.dart';
import '../../features/catalog/domain/queries/catalog_identifiers.dart';
import '../../features/catalog/domain/repositories/store_details_repository.dart';
import '../../features/orders/domain/customer_order.dart';
import '../routing/app_routes.dart';
import '../routing/catalog_route_arguments.dart';
import 'notification_debug_log.dart';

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
    fcmDebug(FcmDebugStage.parse, 'legacy_contract_rejected reason=invalid_shape');
    return null;
  }
  final orderId = _readId(data['orderId']);
  if (orderId == null) {
    fcmDebug(FcmDebugStage.parse, 'legacy_contract_rejected reason=invalid_order_uuid');
    return null;
  }
  final status = data['status'];
  if (!_isLegacyOrderStatus(status)) {
    fcmDebug(FcmDebugStage.parse, 'legacy_contract_rejected reason=invalid_order_status');
    return null;
  }
  fcmDebug(FcmDebugStage.parse, 'legacy_contract_detected order_uuid=valid result=order');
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
    fcmDebug(FcmDebugStage.parse, recipient == null
        ? 'rejected reason=invalid_recipient_uuid'
        : 'rejected reason=authenticated_recipient_mismatch');
    return null;
  }
  if (!data.containsKey('version')) {
    final legacy = _parseLegacyOrder(data);
    if (legacy != null) return legacy;
  }
  if (data['version'] != '1' || recipient == null) {
    if (androidFcmDebugEnabled) {
      final reason = !data.containsKey('version')
          ? 'version_missing'
          : data['version'] != '1' ? 'version_unsupported' : 'recipient_missing';
      fcmDebug(FcmDebugStage.parse, 'result=home reason=$reason');
    }
    return notificationHome;
  }

  final orderId = _readId(data['orderId']);
  final restaurantId = _readId(data['restaurantId']);
  final productId = _readId(data['productId']);
  final type = data['type'];
  final destination = switch (type) {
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
  if (androidFcmDebugEnabled) {
    final reason = destination.kind != NotificationDestinationKind.home
        ? 'valid_contract'
        : switch (type) {
            'general' => 'general_notification',
            'order_status' || 'order_accepted' || 'order_preparing' ||
            'order_delivering' || 'order_delivered' =>
              data.containsKey('orderId') ? 'invalid_order_uuid' : 'order_id_missing',
            'restaurant_offer' || 'restaurant_new' =>
              data.containsKey('restaurantId')
                  ? 'invalid_restaurant_uuid' : 'restaurant_id_missing',
            'product_offer' when restaurantId == null =>
              data.containsKey('restaurantId')
                  ? 'invalid_restaurant_uuid' : 'restaurant_id_missing',
            'product_offer' =>
              data.containsKey('productId') ? 'invalid_product_uuid' : 'product_id_missing',
            _ => data.containsKey('type') ? 'type_unsupported' : 'type_missing',
          };
    fcmDebug(FcmDebugStage.parse, 'result=${destination.kind.name} reason=$reason');
  }
  return destination;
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
    if (!isCurrent()) {
      fcmDebug(FcmDebugStage.route, 'resolver_skipped reason=tap_no_longer_current');
      return null;
    }
    switch (destination.kind) {
      case NotificationDestinationKind.home:
        fcmDebug(FcmDebugStage.route, 'resolver_result=home reason=home_destination');
        return null;
      case NotificationDestinationKind.order:
        final order = await _findOrder(destination.orderId!, owner, isCurrent);
        if (destination.isLegacyOrder) {
          fcmDebug(FcmDebugStage.route, order == null
              ? 'legacy_order_ownership_rejected result=my_orders'
              : 'legacy_order_ownership_verified legacy_destination=order_details');
        }
        fcmDebug(FcmDebugStage.route,
            order == null ? 'resolver_result=my_orders' : 'resolver_result=order_details');
        return order == null
            ? const RouteSettings(name: AppRoutes.myOrders)
            : RouteSettings(name: AppRoutes.orderDetails, arguments: order);
      case NotificationDestinationKind.restaurant:
      case NotificationDestinationKind.product:
        final storeId = destination.restaurantId!;
        final store = (await getStore(storeId)).store;
        if (!isCurrent()) {
          fcmDebug(FcmDebugStage.route, 'resolver_skipped reason=tap_changed_during_store_lookup');
          return null;
        }
        if (!store.isActive || store.id.toLowerCase() != storeId) {
          fcmDebug(FcmDebugStage.route, 'resolver_result=home reason='
              '${!store.isActive ? 'store_inactive' : 'store_id_mismatch'}');
          return null;
        }
        final itemId = destination.productId;
        final item = itemId == null ? null : await findProduct(itemId, storeId);
        if (!isCurrent()) {
          fcmDebug(FcmDebugStage.route, 'resolver_skipped reason=tap_changed_during_product_lookup');
          return null;
        }
        if (itemId != null && (item == null || !item.isActive ||
            item.id.toLowerCase() != itemId)) {
          fcmDebug(FcmDebugStage.route, 'resolver_result=home reason='
              '${item == null ? 'product_not_found'
                  : !item.isActive ? 'product_inactive' : 'product_id_mismatch'}');
          return null;
        }
        final args = StoreDetailsArguments(store: store, initialItem: item);
        if (!args.isValid) {
          fcmDebug(FcmDebugStage.route, 'resolver_result=home reason=invalid_store_arguments');
          return null;
        }
        fcmDebug(FcmDebugStage.route,
            'resolver_result=${item == null ? 'store_details' : 'product_details'}');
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
      if (!isCurrent()) {
        fcmDebug(FcmDebugStage.route, 'order_lookup_stopped reason=tap_no_longer_current');
        return null;
      }
      final result = await getMyOrders(page);
      if (!isCurrent()) {
        fcmDebug(FcmDebugStage.route, 'order_lookup_stopped reason=tap_changed_during_lookup');
        return null;
      }
      if (result.pageNumber != page) {
        fcmDebug(FcmDebugStage.route, 'order_lookup_stopped reason=page_number_mismatch');
        return null;
      }
      final previousCount = seen.length;
      for (final order in result.items) {
        final key = order.id.toLowerCase();
        if (key == id) {
          final customer = order.userId?.trim().toLowerCase();
          if (customer != null && customer != owner) {
            fcmDebug(FcmDebugStage.route, 'order_lookup_rejected reason=order_owner_mismatch');
            return null;
          }
          fcmDebug(FcmDebugStage.route, 'order_lookup_matched page=$page');
          return order;
        }
        seen.add(key);
      }
      if (!result.hasNextPage || seen.length == previousCount) {
        fcmDebug(FcmDebugStage.route, 'order_lookup_stopped reason='
            '${!result.hasNextPage ? 'order_not_found' : 'pagination_no_progress'}');
        return null;
      }
    }
    fcmDebug(FcmDebugStage.route, 'order_lookup_stopped reason=page_limit');
    return null;
  }
}
