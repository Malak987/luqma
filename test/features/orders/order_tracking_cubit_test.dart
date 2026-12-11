import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/features/orders/domain/customer_order.dart';
import 'package:luqma_app/features/orders/domain/order_repository.dart';
import 'package:luqma_app/features/orders/presentation/order_tracking_cubit.dart';

const _preparing = CustomerOrder(id: 'tracked', status: 2, items: []);
const _ready = CustomerOrder(id: 'tracked', status: 3, items: []);

class _Orders extends Fake implements OrderRepository {
  var reads = 0;
  final firstResponse = Completer<OrdersPage>();

  @override
  Future<OrdersPage> myOrders({required int pageNumber, int? status}) async {
    reads++;
    if (reads == 1) return firstResponse.future;
    return const OrdersPage([_ready], 1, false);
  }
}

void main() {
  test('coalesces refreshes and keeps the first observed ready time', () async {
    final orders = _Orders();
    final cubit = OrderTrackingCubit(() => GetMyOrdersUseCase(orders), _preparing);
    addTearDown(cubit.close);

    final pending = cubit.refresh();
    await cubit.refresh();
    expect(orders.reads, 1);
    expect(cubit.state.order.status, 2);

    orders.firstResponse.complete(const OrdersPage([_ready], 1, false));
    expect(await pending, isTrue);
    final readyTime = cubit.state.observedReady;
    expect(readyTime, isNotNull);
    expect(cubit.state.refreshCount, 1);
    expect(cubit.state.order.status, 3);

    expect(await cubit.refresh(), isTrue);
    expect(cubit.state.refreshCount, 2);
    expect(cubit.state.observedReady, readyTime);
  });

  test('a failed minute refresh keeps the last confirmed status', () async {
    final orders = _Orders();
    final cubit = OrderTrackingCubit(() => GetMyOrdersUseCase(orders), _preparing);
    addTearDown(cubit.close);

    final pending = cubit.refresh();
    orders.firstResponse.completeError(StateError('offline'));
    expect(await pending, isFalse);
    expect(cubit.state.order, _preparing);
    expect(cubit.state.refreshCount, 0);
  });

  test('does not reread the whole history after the order is located', () async {
    final orders = _PagedOrders();
    final cubit = OrderTrackingCubit(
      () => GetMyOrdersUseCase(orders),
      const CustomerOrder(id: 'tracked', status: 2, items: []),
    );
    addTearDown(cubit.close);

    expect(await cubit.refresh(), isFalse);
    expect(orders.pages, [1, 2, 3]);
    orders.placeOnPage = 4;
    expect(await cubit.refresh(), isTrue);
    expect(orders.pages, [1, 2, 3, 4]);
    orders.pages.clear();
    orders.placeOnPage = 5;
    expect(await cubit.refresh(), isTrue);
    expect(orders.pages, [4, 5]);
  });
}

class _PagedOrders extends Fake implements OrderRepository {
  final pages = <int>[];
  int? placeOnPage;

  @override
  Future<OrdersPage> myOrders({required int pageNumber, int? status}) async {
    pages.add(pageNumber);
    final found = placeOnPage == pageNumber;
    return OrdersPage(
      found ? const [CustomerOrder(id: 'tracked', status: 3, items: [])] : const [],
      pageNumber,
      pageNumber < 8,
    );
  }
}
