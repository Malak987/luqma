import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/features/cart/domain/entities/cart.dart';
import 'package:luqma_app/features/orders/domain/customer_order.dart';
import 'package:luqma_app/features/orders/domain/order_repository.dart';
import 'package:luqma_app/features/orders/presentation/my_orders_page.dart';
import 'package:luqma_app/features/orders/presentation/order_cubits.dart';
import 'package:luqma_app/features/orders/presentation/order_details_page.dart';
import 'package:luqma_app/features/orders/presentation/order_tracking.dart';
import 'package:luqma_app/features/orders/presentation/restaurant_review.dart';
import 'package:luqma_app/features/orders/presentation/table_picker.dart';

import '../../cart/support/responsive_sweep.dart';

class _OrderRepository extends Fake implements OrderRepository {}

class _Tables extends Fake implements GetStoreTablesUseCase {
  @override
  Future<List<RestaurantTable>> call(String storeId, Cart cart) async => [
        for (var i = 1; i <= 8; i++)
          RestaurantTable(
              id: 't$i', storeId: 'store', name: 'Table $i', capacity: i),
      ];
}

class _Orders extends Fake implements GetMyOrdersUseCase {
  @override
  Future<OrdersPage> call(int page, int? status) async =>
      OrdersPage([for (var s = 0; s < 6; s++) _order(s, s % 3)], page, false);
}

CustomerOrder _order(int status, int type) => CustomerOrder(
      id: 'order-$status-$type-0123456789abcdef',
      storeId: 'store',
      storeNameAr: 'مطعم لقمة الشامي للمشويات والمقبلات',
      storeNameEn: 'Luqma Levantine Grill and Mezze House',
      orderType: type,
      status: status,
      tableName: 'Table 12',
      tableCapacity: 4,
      subTotal: 9999999,
      deliveryFee: 99999,
      discountAmount: 9999,
      totalAmount: 9999999,
      notes: 'Please ring the bell twice and leave at the door',
      createdDateTime: DateTime.utc(2026, 11, 28, 18, 30),
      driver: const OrderDriver(
          name: 'Mohamed Abdelrahman',
          phone: '+201000000000',
          plate: 'ABC 123'),
      items: const [
        OrderLine(
          nameAr: 'طبق مشويات مشكلة كبير جدا',
          nameEn: 'Very large mixed grill platter',
          quantity: 99,
          unitPrice: 9999999,
          lineTotal: 9999999,
          addons: [OrderAddon(nameAr: 'إضافة للصنف', price: 100)],
        ),
      ],
    );

void main() {
  for (final (status, type) in [(0, 0), (2, 0), (5, 1), (3, 2), (6, 0)]) {
    responsiveSweep('order details s$status t$type',
        (tester, locale, scale) async {
      await tester.pumpWidget(sweepApp(
          locale: locale,
          scale: scale,
          home: OrderDetailsPage(_order(status, type))));
      await tester.pump(const Duration(milliseconds: 500));
    });
  }

  responsiveSweep('order progress panel', (tester, locale, scale) async {
    await tester.pumpWidget(sweepApp(
      locale: locale,
      scale: scale,
      home: const Scaffold(
          body: SingleChildScrollView(
              child: OrderProgressPanel(status: 2, orderType: 0))),
    ));
    await tester.pump(const Duration(milliseconds: 500));
  });

  responsiveSweep('my orders', (tester, locale, scale) async {
    final cubit = MyOrdersCubit(_Orders());
    addTearDown(cubit.close);
    await cubit.reload(null);
    await tester.pumpWidget(sweepApp(
      locale: locale,
      scale: scale,
      home: BlocProvider.value(value: cubit, child: const MyOrdersPage()),
    ));
    await tester.pump(const Duration(milliseconds: 500));
  });

  responsiveSweep('table picker', (tester, locale, scale) async {
    final cubit =
        CheckoutCubit(PlaceOrderUseCase(_OrderRepository()), _Tables());
    addTearDown(cubit.close);
    await tester.pumpWidget(sweepApp(
      locale: locale,
      scale: scale,
      home: BlocProvider.value(
        value: cubit,
        child: Scaffold(
          body: ListView(children: [
            TablePicker(
              storeId: 'store',
              cart: Cart(items: const [], totalQuantity: 0, subTotal: 0),
              selected: null,
              onSelected: (_) {},
            ),
          ]),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  });

  responsiveSweep('restaurant review', (tester, locale, scale) async {
    await tester.pumpWidget(sweepApp(
      locale: locale,
      scale: scale,
      home: const Scaffold(
          body: SingleChildScrollView(child: RestaurantReview('store'))),
    ));
    await tester.pump(const Duration(milliseconds: 500));
  });
}
