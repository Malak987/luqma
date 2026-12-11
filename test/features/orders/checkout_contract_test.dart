import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/error/failures.dart';
import 'package:luqma_app/core/localization/translations/order_translations.dart';
import 'package:luqma_app/features/cart/domain/usecases/add_to_cart_use_case.dart';
import 'package:luqma_app/features/cart/domain/usecases/clear_cart_use_case.dart';
import 'package:luqma_app/features/cart/domain/usecases/get_my_cart_use_case.dart';
import 'package:luqma_app/features/cart/domain/usecases/update_to_cart_use_case.dart';
import 'package:luqma_app/features/cart/presentation/cubit/cart_cubit.dart';
import 'package:luqma_app/features/orders/data/order_mapper.dart';
import 'package:luqma_app/features/orders/domain/customer_order.dart';
import 'package:luqma_app/features/orders/domain/order_repository.dart';
import 'package:luqma_app/features/orders/domain/payment_method.dart';
import 'package:luqma_app/features/orders/presentation/order_cubits.dart';

import '../cart/support/cart_fixtures.dart';

const _receipt = CustomerOrder(id: 'receipt', items: []);
const _address = '30000000-abcd-4000-8000-000000000001';
const _table = RestaurantTable(id: 'table', storeId: 'store');
const _network = FailureException(Failure(FailureCode.network));

class _Orders extends Fake implements OrderRepository {
  final calls = <(CheckoutMethod, String?, String?)>[];
  final submitted = Completer<void>();
  Future<CustomerOrder> Function()? respond;

  @override
  Future<CustomerOrder> checkout({
    required CheckoutMethod method,
    required PaymentMethod paymentMethod,
    String? addressId,
    String? tableId,
    String? offerCode,
    String? notes,
  }) async {
    calls.add((method, addressId, tableId));
    if (!submitted.isCompleted) submitted.complete();
    return respond == null ? _receipt : await respond!();
  }
}

class _UnusedTables extends Fake implements GetStoreTablesUseCase {}

void main() {
  final reviewed = cart(items: [cartLine()]);
  late _Orders orders;
  late FakeCartRepository cartRepository;
  late CartCubit basket;
  late CheckoutCubit checkout;
  late PlaceOrderUseCase place;

  setUp(() {
    orders = _Orders();
    cartRepository = FakeCartRepository()..currentCart = reviewed;
    basket = CartCubit(
      addToCartUseCase: AddToCartUseCase(cartRepository),
      updateToCartUseCase: UpdateToCartUseCase(cartRepository),
      clearCartUseCase: ClearCartUseCase(cartRepository),
      getMyCartUseCase: GetMyCartUseCase(cartRepository),
    );
    place = PlaceOrderUseCase(orders);
    checkout = CheckoutCubit(place, _UnusedTables());
  });
  tearDown(() async {
    await checkout.close();
    await basket.close();
  });

  final validation = throwsA(isA<FailureException>().having(
    (e) => e.failure.code, 'code', FailureCode.validation,
  ));
  for (final method in CheckoutMethod.values) {
    if (!method.isConfirmed) {
      test('unconfirmed ${method.name} never reads or submits a cart', () async {
        expect(() => place(method, paymentMethod: PaymentMethod.cash, addressId: _address, storeId: 'store', table: _table), validation);
        await checkout.submit(basket, reviewed, method, addressId: _address, table: _table);
        expect(cartRepository.getMyCartCalls, 0);
        expect(orders.calls, isEmpty);
      });
    } else {
      test('confirmed ${method.name} sends only its applicable selection', () async {
        await place(method, paymentMethod: PaymentMethod.cash, addressId: _address, storeId: 'store', table: _table);
        expect(orders.calls, [(method,
          method == CheckoutMethod.delivery ? _address : null,
          method == CheckoutMethod.dineIn ? _table.id : null,
        )]);
      });
    }
  }

  test('delivery requires an address', () {
    expect(() => place(CheckoutMethod.delivery, paymentMethod: PaymentMethod.cash), validation);
    expect(orders.calls, isEmpty);
  }, skip: !CheckoutMethod.delivery.isConfirmed);
  test('dine-in rejects a different restaurant’s table', () {
    expect(() => place(CheckoutMethod.dineIn, paymentMethod: PaymentMethod.cash, storeId: 'elsewhere', table: _table), validation);
    expect(orders.calls, isEmpty);
  }, skip: !CheckoutMethod.dineIn.isConfirmed);

  Future<void> pickup() => checkout.submit(basket, reviewed, CheckoutMethod.pickup);
  group('confirmed pickup', () {
    test('ignores taps during submission and after confirmation', () async {
      final response = Completer<CustomerOrder>();
      orders.respond = () => response.future;
      final pending = pickup();
      await orders.submitted.future;
      expect(checkout.state.busy, isTrue);
      await pickup();
      response.complete(_receipt);
      await pending;
      expect(checkout.state.order, _receipt);
      await pickup();
      expect(orders.calls, hasLength(1));
    });
    test('lost response after sending opens history and blocks another POST', () async {
      orders.respond = () async => throw _network;
      await pickup();
      expect(checkout.state.checkHistory, isTrue);
      expect(checkout.state.order, isNull);
      await pickup();
      expect(orders.calls, hasLength(1));
    });
    test('changed server cart requires review before sending', () async {
      cartRepository.currentCart = cart(items: [cartLine(quantity: 1)]);
      await pickup();
      expect(checkout.state.failure?.backendCode, 'review_cart');
      expect(checkout.state.checkHistory, isFalse);
      expect(orders.calls, isEmpty);
    });
    test('empty cart and a rate limit are not submitted twice', () async {
      await checkout.submit(basket, cart(items: const []), CheckoutMethod.pickup);
      expect(orders.calls, isEmpty);
      expect(checkout.state.order, isNull);
      orders.respond = () async => throw const FailureException(
            Failure(FailureCode.network, backendCode: 'rate_limited'),
          );
      await pickup();
      expect(checkout.state.checkHistory, isTrue);
      expect(checkout.state.failure?.backendCode, 'rate_limited');
      expect(
        OrderTranslations(const Locale('en')).failure(checkout.state.failure!),
        'Too many requests. Wait a moment, then try again.',
      );
      await pickup();
      expect(orders.calls, hasLength(1));
    });
    test('network failure before sending stays retryable', () async {
      cartRepository.error = _network;
      await pickup();
      expect(checkout.state.failure?.code, FailureCode.network);
      expect(checkout.state.checkHistory, isFalse);
      expect(orders.calls, isEmpty);
    });
  }, skip: !CheckoutMethod.pickup.isConfirmed);

  test('table membership, activation, identity and displayed fields', () {
    final active = {'id': 't2', 'storeId': 'store', 'name': 'ط2', 'capacity': 4, 'isActive': true};
    final tables = readTables([active, {...active, 'id': 't3', 'isActive': false},
      {...active, 'id': 't4', 'storeId': 'elsewhere'}], 'store');
    expect(tables.single.id, 't2');
    expect(tables.single.name, 'ط2');
    expect(tables.single.capacity, 4);
    for (final key in ['id', 'storeId']) {
      expect(() => readTables([Map.of(active)..remove(key)], 'store'), throwsFormatException);
    }
  });

  for (final lang in ['ar', 'en']) {
    test('order labels in $lang follow observed codes and method configuration', () {
      final copy = OrderTranslations(Locale(lang));
      expect(copy.statusLabel(0), lang == 'ar' ? 'طلب جديد' : 'New order');
      expect(copy.statusLabel(6), lang == 'ar' ? 'ملغي' : 'Cancelled');
      final labels = lang == 'ar'
          ? ['تم التأكيد', 'جارٍ التحضير', 'تم التحضير', 'في الطريق', 'تم التسليم']
          : ['Confirmed', 'Preparing', 'Ready', 'On the way', 'Delivered'];
      for (var code = 1; code <= 5; code++) {
        expect(copy.statusLabel(code), labels[code - 1]);
      }
      expect(copy.methodCode(0), copy.methodName(CheckoutMethod.pickup));
      expect(copy.methodCode(1), copy.methodName(CheckoutMethod.dineIn));
      expect(copy.methodCode(2), copy.methodName(CheckoutMethod.delivery));
      expect(copy.methodCode(3), '${lang == 'ar' ? 'نوع الطلب' : 'Order type'} ${copy.count(3)}');
    });
  }
}
