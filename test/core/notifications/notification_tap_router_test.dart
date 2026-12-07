import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/notifications/notification_destination_resolver.dart';
import 'package:luqma_app/core/notifications/notification_tap_router.dart';
import 'package:luqma_app/core/routing/app_routes.dart';
import 'package:luqma_app/core/routing/catalog_route_arguments.dart';
import 'package:luqma_app/features/catalog/domain/entities/menu_item.dart';
import 'package:luqma_app/features/catalog/domain/entities/store.dart';
import 'package:luqma_app/features/catalog/domain/repositories/store_details_repository.dart';
import 'package:luqma_app/features/orders/domain/customer_order.dart';

const _owner = '10000000-0000-4000-8000-000000000001';
const _otherOwner = '10000000-0000-4000-8000-000000000002';
const _orderId = '20000000-0000-4000-8000-000000000001';
const _storeId = '30000000-0000-4000-8000-000000000001';
const _itemId = '40000000-0000-4000-8000-000000000001';
const _order = CustomerOrder(id: _orderId, userId: _owner, items: []);
const _store = Store(id: _storeId, nameAr: 'مطعم', nameEn: 'Restaurant',
  mainCategoryId: '50000000-0000-4000-8000-000000000001', isActive: true);

Map<String, dynamic> _payload(String type, [Map<String, dynamic> fields = const {}]) =>
    {'version': '1', 'recipientUserId': _owner, 'type': type, ...fields};

const _legacyPayload = {
  'orderId': _orderId,
  'type': 'backend-test-event',
  'status': '3',
};

void main() {
  test('accepts all order types and bounds other payloads to a safe destination', () {
    for (final type in ['order_status', 'order_accepted', 'order_preparing',
      'order_delivering', 'order_delivered']) {
      final parsed = parseNotificationDestination(_payload(type, {'orderId': _orderId}), _owner);
      expect(parsed?.kind, NotificationDestinationKind.order);
      expect(parsed?.orderId, _orderId);
      expect(parsed?.isLegacyOrder, isFalse);
    }
    for (final type in ['restaurant_offer', 'restaurant_new']) {
      final parsed = parseNotificationDestination(
        _payload(type, {'restaurantId': _storeId}), _owner);
      expect(parsed?.kind, NotificationDestinationKind.restaurant);
      expect(parsed?.restaurantId, _storeId);
    }
    expect(parseNotificationDestination({}, _owner), notificationHome);
    expect(parseNotificationDestination(_payload('general'), _owner), notificationHome);
    expect(parseNotificationDestination(_payload('unknown', {'route': '/order-details'}), _owner),
      notificationHome);
    expect(parseNotificationDestination(_payload('order_status'), _owner), notificationHome);
    expect(parseNotificationDestination(_payload('product_offer', {'productId': _itemId}), _owner),
      notificationHome);
    expect(parseNotificationDestination(_payload('general', {'recipientUserId': _otherOwner}), _owner),
      isNull);
    expect(parseNotificationDestination({'version': '1', 'type': 'order_status', 'orderId': _orderId},
      _owner), notificationHome);
  });

  test('recognizes only the narrow unversioned order shape', () {
    for (final status in ['3', 3, 'OutForDelivery', 'Cancelled']) {
      final parsed = parseNotificationDestination(
        {..._legacyPayload, 'status': status}, _owner,
      );
      expect(parsed?.kind, NotificationDestinationKind.order);
      expect(parsed?.orderId, _orderId);
      expect(parsed?.isLegacyOrder, isTrue);
    }
    for (final malformed in [
      {..._legacyPayload, 'orderId': 'not-a-uuid'},
      {..._legacyPayload}..remove('status'),
      {..._legacyPayload, 'status': '7'},
      {..._legacyPayload, 'type': ' '},
      {..._legacyPayload, 'type': 'product_offer'},
      {..._legacyPayload, 'route': '/order-details'},
      {..._legacyPayload, 'version': '1'},
      {..._legacyPayload, 'version': '2', 'recipientUserId': _owner},
      {..._legacyPayload, 'version': null},
    ]) {
      expect(parseNotificationDestination(malformed, _owner), notificationHome);
    }
    for (final recipient in [_otherOwner, 'invalid', null]) {
      expect(parseNotificationDestination(
        {..._legacyPayload, 'recipientUserId': recipient}, _owner,
      ), isNull);
    }
  });

  testWidgets('opens the authorized order from a later page once the shell is ready',
      (tester) async {
    final reads = <int>[];
    final resolver = NotificationDestinationResolver(
      getMyOrders: (page) async {
        reads.add(page);
        return page == 1
            ? const OrdersPage([CustomerOrder(id: 'another', items: [])], 1, true)
            : const OrdersPage([_order], 2, false);
      },
      getStore: (_) async => throw StateError('Unexpected store lookup'),
      findProduct: (productId, storeId) async => throw StateError('Unexpected product lookup'),
    );
    final router = NotificationTapRouter(resolve: resolver.resolve);
    final routes = <RouteSettings?>[];
    final data = _payload('order_status', {'orderId': _orderId});
    router.open(_legacyPayload, owner: _owner, isCurrent: () => true);
    router.open(data, owner: _owner, isCurrent: () => true);
    await tester.pump();
    expect(reads, isEmpty);
    final detach = router.attach(routes.add);
    addTearDown(detach);
    await tester.pump();

    expect(reads, [1, 2]);
    expect(routes.single?.name, AppRoutes.orderDetails);
    expect(routes.single?.arguments, _order);
    router.open(data, owner: _owner, isCurrent: () => true);
    await tester.pump();
    expect(routes, hasLength(1));
  });

  test('restaurant and product resolve to the existing store route', () async {
    final item = MenuItem(id: _itemId, menuCategoryId: _store.mainCategoryId,
      menuCategoryNameAr: 'قائمة', menuCategoryNameEn: 'Menu', nameAr: 'صنف',
      nameEn: 'Item', descriptionAr: '', descriptionEn: '', price: 50,
      compareAtPrice: 60, imageUrl: '', isSoldByWeight: false, weight: null,
      isActive: true);
    final resolver = NotificationDestinationResolver(
      getMyOrders: (_) async => throw StateError('Unexpected order lookup'),
      getStore: (id) async {
        expect(id, _storeId);
        return StoreDetailsSnapshot(_store, DateTime(2026));
      },
      findProduct: (id, store) async {
        expect((id, store), (_itemId, _storeId));
        return item;
      },
    );
    final restaurant = parseNotificationDestination(
      _payload('restaurant_offer', {'restaurantId': _storeId}), _owner)!;
    final storeRoute = await resolver.resolve(restaurant, _owner, () => true);
    expect(storeRoute?.name, AppRoutes.storeDetails);
    expect((storeRoute?.arguments as StoreDetailsArguments).initialItem, isNull);

    final product = parseNotificationDestination(
      _payload('product_offer', {'restaurantId': _storeId, 'productId': _itemId}), _owner)!;
    final productRoute = await resolver.resolve(product, _owner, () => true);
    expect(productRoute?.name, AppRoutes.storeDetails);
    expect((productRoute?.arguments as StoreDetailsArguments).initialItem, item);
  });

  testWidgets('a foreign order falls back to My Orders and a failed store lookup to Home',
      (tester) async {
    final resolver = NotificationDestinationResolver(
      getMyOrders: (_) async => const OrdersPage(
        [CustomerOrder(id: _orderId, userId: _otherOwner, items: [])], 1, false),
      getStore: (_) async => throw StateError('Store unavailable'),
      findProduct: (productId, storeId) async => null,
    );
    final routes = <RouteSettings?>[];
    final router = NotificationTapRouter(resolve: resolver.resolve);
    addTearDown(router.attach(routes.add));
    router.open(_legacyPayload, owner: _owner, isCurrent: () => true);
    await tester.pump();
    router.open(_payload('restaurant_offer', {'restaurantId': _storeId}), owner: _owner, isCurrent: () => true);
    await tester.pump();
    expect(routes.first?.name, AppRoutes.myOrders);
    expect(routes.last, isNull);
  });

  testWidgets('legacy navigation rechecks the session after the order lookup',
      (tester) async {
    final lookup = Completer<OrdersPage>();
    final resolver = NotificationDestinationResolver(
      getMyOrders: (page) => lookup.future,
      getStore: (id) async => throw StateError('Unexpected store lookup'),
      findProduct: (productId, storeId) async => null,
    );
    final router = NotificationTapRouter(resolve: resolver.resolve);
    final routes = <RouteSettings?>[];
    addTearDown(router.attach(routes.add));
    var sessionValid = true;
    router.open(_legacyPayload,
        owner: _owner,
        isCurrent: () => true,
        confirmSession: () async => sessionValid);
    await tester.pump();
    sessionValid = false;
    lookup.complete(const OrdersPage([_order], 1, false));
    await tester.pump();
    expect(routes, isEmpty);
  });

  testWidgets('clearing the queue during an in-flight lookup prevents stale navigation',
      (tester) async {
    final lookup = Completer<RouteSettings?>();
    final router = NotificationTapRouter(
      resolve: (destination, owner, isCurrent) => lookup.future,
    );
    final routes = <RouteSettings?>[];
    addTearDown(router.attach(routes.add));
    router.open(_legacyPayload, owner: _owner, isCurrent: () => true);
    await tester.pump();
    router.clear();
    lookup.complete(const RouteSettings(name: AppRoutes.orderDetails, arguments: _order));
    await tester.pump();
    expect(routes, isEmpty);
  });
}
