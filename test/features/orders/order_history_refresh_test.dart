import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/features/orders/domain/customer_order.dart';
import 'package:luqma_app/features/orders/domain/order_repository.dart';
import 'package:luqma_app/features/orders/presentation/order_cubits.dart';
import 'package:luqma_app/features/orders/presentation/order_tracking_cubit.dart';

class _Orders extends Fake implements OrderRepository {
  final pages = <int>[];

  @override
  Future<OrdersPage> myOrders({required int pageNumber, int? status}) async {
    pages.add(pageNumber);
    final items = <CustomerOrder>[
      CustomerOrder(id: 'page-$pageNumber', status: pages.length, items: const []),
    ];
    if (pageNumber == 1 && pages.length >= 3) {
      items.insert(0, const CustomerOrder(id: 'new-order', status: 1, items: []));
    }
    return OrdersPage(items, pageNumber, pageNumber < 4);
  }
}

void main() {
  test('silent refresh reads the newest page and one older page', () async {
    final orders = _Orders();
    final cubit = MyOrdersCubit(GetMyOrdersUseCase(orders));
    addTearDown(cubit.close);

    for (var i = 0; i < 4; i++) {
      await cubit.loadNext();
    }
    expect(cubit.state.page, 4);
    orders.pages.clear();

    await cubit.refreshSilently();
    expect(orders.pages, [1, 2]);
    await cubit.refreshSilently();
    expect(orders.pages, [1, 2, 1, 3]);
    expect(cubit.state.items.map((order) => order.id), contains('new-order'));
    expect(cubit.state.items.length, 5);
  });

  test('opening and closing order cubits does not throw', () async {
    for (var i = 0; i < 30; i++) {
      final orders = _Orders();
      final tracking = OrderTrackingCubit(
        () => GetMyOrdersUseCase(orders),
        const CustomerOrder(id: 'tracked', status: 1, items: []),
      );
      final history = MyOrdersCubit(GetMyOrdersUseCase(orders));
      await history.loadNext();
      await tracking.refresh();
      await tracking.close();
      await history.close();
    }
  });
}
