import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/error/failures.dart';
import 'package:luqma_app/core/network/api_constants.dart';
import 'package:luqma_app/core/network/dio_client.dart';
import 'package:luqma_app/core/network/retry_interceptor.dart';
import 'package:luqma_app/core/payments/insta_pay_destination.dart';
import 'package:luqma_app/core/storage/secure_storage_service.dart';
import 'package:luqma_app/features/catalog/data/models/store_model.dart';
import 'package:luqma_app/features/catalog/data/repositories/store_fulfillment_cache.dart';
import 'package:luqma_app/features/catalog/domain/entities/store.dart';
import 'package:luqma_app/features/catalog/domain/repositories/store_details_repository.dart';
import 'package:luqma_app/features/catalog/domain/usecases/ensure_store_open_use_case.dart';
import 'package:luqma_app/features/catalog/domain/usecases/get_store_details_use_case.dart';
import 'package:luqma_app/features/orders/data/order_mapper.dart';
import 'package:luqma_app/features/orders/data/order_remote_data_source.dart';
import 'package:luqma_app/features/orders/domain/customer_order.dart';
import 'package:luqma_app/features/orders/domain/payment_method.dart';
import 'package:luqma_app/features/orders/domain/order_repository.dart';

const _developmentLink = 'https://ipn.eg/S/test_diner/instapay/Test1';
const _otherStoreLink = 'https://ipn.eg/S/fake_diner/instapay/Test2';
const _recipientNumber = '01200000001';
const _storeId = '30000000-abcd-4000-8000-000000000001';
const _otherStoreId = '30000000-abcd-4000-8000-000000000002';
const _categoryId = '30000000-abcd-4000-8000-000000000003';

Map<String, Object?> _storeJson(String id) => {
      'id': id,
      'nameAr': 'مطعم الاختبار',
      'nameEn': 'Test Diner',
      'mainCategoryId': _categoryId,
      'isActive': true,
      'isOpenNow': true,
      'phoneNumber': '01000000000',
    };

Store _store({String id = _storeId, Map<String, Object?> fields = const {}}) =>
    StoreModel.fromJson({..._storeJson(id), ...fields}).toDomain();

Map<String, Object?> _orderJson({
  int paymentMethod = 1,
  String? storeId = _storeId,
  num? totalAmount = 125.5,
  String? instaPayNumber = 'test_diner@instapay',
  String? instaPayName = 'Test recipient',
  Object? instaPayPaymentLink = _developmentLink,
}) =>
    {
      'id': 'order-1',
      'userId': 'customer-1',
      'storeId': storeId,
      'status': 0,
      'paymentMethod': paymentMethod,
      'totalAmount': totalAmount,
      'instaPayNumber': instaPayNumber,
      'instaPayName': instaPayName,
      'instaPayPaymentLink': instaPayPaymentLink,
      'items': <Object>[],
    };

class _StoreDetails extends Fake implements StoreDetailsRepository {
  _StoreDetails(this.store);

  Store store;
  int freshReads = 0;

  @override
  Future<StoreDetailsSnapshot> get(String id,
      {StoreDetailsLocation? location, bool force = false}) async {
    if (force) freshReads++;
    return StoreDetailsSnapshot(store, DateTime.utc(2026));
  }
}

class _Orders extends Fake implements OrderRepository {
  final payments = <PaymentMethod>[];
  final offerCodes = <String?>[];
  CustomerOrder receipt = readOrder(_orderJson());

  @override
  Future<CustomerOrder> checkout({
    required CheckoutMethod method,
    required PaymentMethod paymentMethod,
    String? addressId,
    String? tableId,
    String? offerCode,
    String? notes,
  }) async {
    payments.add(paymentMethod);
    offerCodes.add(offerCode);
    return receipt;
  }
}

class _Session extends SecureStorageService {
  _Session() : super(const FlutterSecureStorage());

  @override
  Future<String?> getToken() async => 'test-token';
}

Matcher _failure(FailureCode code, [String? backendCode]) =>
    throwsA(isA<FailureException>()
        .having((error) => error.failure.code, 'code', code)
        .having(
            (error) => error.failure.backendCode, 'backendCode', backendCode));

void main() {
  test('uses only the official per-store link and never uses the phone number',
      () {
    final first = _store(fields: {
      'instaPayPaymentLink': _developmentLink,
      'instaPayNumber': 'test_diner@instapay',
      'isPickup': true,
      'isDineIn': false,
      'isDelivery': false,
    }).withDistanceKm(2.5);
    final second = _store(id: _otherStoreId, fields: {
      'instaPayPaymentLink': _otherStoreLink,
      'instaPayNumber': '01000000001',
    });
    expect(first.instaPay?.link.toString(), _developmentLink);
    expect(first.instaPay?.recipient, 'test_diner@instapay');
    expect(second.instaPay?.link.toString(), _otherStoreLink);
    expect(second.instaPay?.recipient, 'fake_diner@instapay');
    expect(second.instaPayNumber, '01000000001');
    expect(second.phoneNumber, '01000000000');
    expect(first.fulfillment, (pickup: true, dineIn: false, delivery: false));
    expect(_store().instaPay, isNull);
    expect(
        _store(fields: {
          'instaPayCheckoutEnabled': false,
          'instaPayPaymentLink': _developmentLink,
          'instaPayNumber': _recipientNumber,
        }).instaPay,
        isNull);
    expect(
        _store(fields: {
          'instaPayPaymentLink': _developmentLink,
          'instaPayNumber': 'fake_diner@instapay',
        }).instaPay,
        isNull);
  });

  test('checks an InstaPay IPA supplied in the store name field', () {
    final fields = {
      'instaPayNumber': _recipientNumber,
      'instaPayPaymentLink': _developmentLink,
      'instaPayName': 'test_diner@instapay',
    };
    final valid = _store(fields: fields).instaPay;
    expect(valid?.recipient, 'test_diner@instapay');
    expect(valid?.recipientName, isNull);
    expect(
      _store(fields: {...fields, 'instaPayName': 'fake_diner@instapay'}).instaPay,
      isNull,
    );
  });

  test('store fields enable manual InstaPay without inventing a payment link',
      () {
    final restaurant = _store(fields: {
      'isPickup': false,
      'isDineIn': true,
      'isDelivery': true,
      'instaPayNumber': _recipientNumber,
      'instaPayName': null,
      'instaPayPaymentLink': null,
    });
    expect(restaurant.instaPay?.recipient, _recipientNumber);
    expect(restaurant.instaPay?.link, isNull);
    expect(restaurant.instaPay?.recipientName, isNull);
    expect(CheckoutMethod.pickup.isAvailableFor(restaurant), isFalse);
    expect(CheckoutMethod.delivery.isAvailableFor(restaurant),
        CheckoutMethod.delivery.isConfirmed);
    expect(CheckoutMethod.dineIn.isAvailableFor(restaurant),
        CheckoutMethod.dineIn.isConfirmed);
    expect(restaurant.canAcceptOrders, isTrue);
    final disabled = _store(fields: {
      'isPickup': false,
      'isDineIn': false,
      'isDelivery': false,
      'instaPayNumber': '0212345678',
    });
    expect(disabled.hasAvailableFulfillment, isFalse);
    expect(disabled.canAcceptOrders, isFalse);
    expect(disabled.instaPay, isNull);
  });

  test('rejects non-official, altered or unsupported payment URLs', () {
    for (final invalid in [
      null,
      'test_diner@instapay',
      _developmentLink.replaceFirst('https:', 'http:'),
      _developmentLink.replaceFirst('ipn.eg', 'ipn.eg.example.test'),
      _developmentLink.replaceFirst('ipn.eg', 'ipn.eg@example.test'),
      _developmentLink.replaceFirst('ipn.eg', 'user@ipn.eg'),
      _developmentLink.replaceFirst('ipn.eg', 'ipn.eg:8443'),
      _developmentLink.replaceFirst('test_diner', 'test%2Fdiner'),
      '$_developmentLink?amount=10',
      '$_developmentLink#pay',
    ]) {
      expect(InstaPayDestination.tryParse(invalid), isNull, reason: '$invalid');
    }
  });

  test('directory flags survive omitted details for only the same store', () {
    final cache = StoreFulfillmentCache();
    cache.resolve(_store(fields: {'isDelivery': false, 'isPickup': true}));
    expect(cache.resolve(_store(id: _otherStoreId)).isDelivery, isNull);
    final same = cache.resolve(_store(fields: {'isDineIn': true}));
    expect(same.fulfillment, (pickup: true, dineIn: true, delivery: false));
    expect(
        cache.resolve(_store(fields: {'isDelivery': true})).isDelivery, isTrue);
  });

  test('an own-store InstaPay receipt exposes exact amount from backend fields',
      () {
    final order = readOrder(_orderJson());
    expect(order.paymentMethod, PaymentMethod.instaPay);
    expect(order.validInstaPayPayment?.amountToCopy, '125.50');

    // InstaPay details present on a cash order must not be treated as InstaPay.
    final cashWithDetails = readOrder({..._orderJson(), 'paymentMethod': 0});
    expect(cashWithDetails.paymentMethod, PaymentMethod.cash);
    expect(cashWithDetails.validInstaPayPayment, isNull);

    for (final overrides in <Map<String, Object?>>[
      {'userId': null},
      {'totalAmount': 125.501},
      {'instaPayPaymentLink': 'https://ipn.eg/S/fake_diner/instapay/Test2'},
      {'instaPayPaymentLink': null, 'instaPayNumber': null, 'instaPayName': null},
      {'paymentMethod': 99},
    ]) {
      expect(readOrder({..._orderJson(), ...overrides}).validInstaPayPayment,
          isNull,
          reason: '$overrides');
    }
    expect(
        readOrder({..._orderJson(), 'storeId': _otherStoreId})
            .validInstaPayPayment
            ?.matchesOrder(_storeId, 125.50),
        isFalse);
    expect(
        readOrder({..._orderJson(), 'totalAmount': 125.51})
            .instaPayPayment
            ?.matchesOrder(_storeId, 125.50),
        isFalse);
  });

  for (final (method, field) in [
    (CheckoutMethod.delivery, 'isDelivery'),
    (CheckoutMethod.pickup, 'isPickup'),
    (CheckoutMethod.dineIn, 'isDineIn'),
  ]) {
    test('does not POST when the store disables ${method.name}', () async {
      final orders = _Orders();
      final details = _StoreDetails(_store(fields: {field: false}));
      final place = PlaceOrderUseCase(orders,
          ensureOpen: EnsureStoreOpenUseCase(GetStoreDetailsUseCase(details)));
      await expectLater(
          place(
            method,
            paymentMethod: PaymentMethod.cash,
            storeId: _storeId,
            addressId: _otherStoreId,
            table: const RestaurantTable(id: 'table-1', storeId: _storeId),
          ),
          _failure(FailureCode.validation, 'fulfillment_unavailable'));
      expect(orders.payments, isEmpty);
      expect(details.freshReads, 1);
    }, skip: !method.isConfirmed);
  }

  test('validates the reviewed payee before sending and validates the receipt',
      () async {
    final orders = _Orders();
    final details = _StoreDetails(_store(fields: {
      'instaPayPaymentLink': _developmentLink,
      'instaPayNumber': 'test_diner@instapay',
    }));
    final place = PlaceOrderUseCase(orders,
        ensureOpen: EnsureStoreOpenUseCase(GetStoreDetailsUseCase(details)));
    await expectLater(
        place(CheckoutMethod.pickup,
            paymentMethod: PaymentMethod.instaPay,
            storeId: _storeId,
            instaPayDestination: InstaPayDestination.tryParse(_otherStoreLink)),
        _failure(FailureCode.validation, 'instapay_unavailable'));
    expect(orders.payments, isEmpty);

    final payee = InstaPayDestination.tryParse(_developmentLink,
        recipient: 'test_diner@instapay')!;
    final receipt = await place(CheckoutMethod.pickup,
        paymentMethod: PaymentMethod.instaPay,
        storeId: _storeId,
        instaPayDestination: payee);
    expect(receipt.paymentMethod, PaymentMethod.instaPay);
    expect(receipt.validInstaPayPayment?.destination.link.toString(),
        _developmentLink);
    expect(orders.payments, [PaymentMethod.instaPay]);

    // If the server echoes a cash order for an InstaPay checkout, do not
    // silently switch to cash and do not resubmit.
    orders.receipt = readOrder({..._orderJson(), 'paymentMethod': 0});
    await expectLater(
        place(CheckoutMethod.pickup,
            paymentMethod: PaymentMethod.instaPay,
            storeId: _storeId,
            instaPayDestination: payee),
        _failure(FailureCode.unknown, 'instapay_unconfirmed'));
    expect(orders.payments, [PaymentMethod.instaPay, PaymentMethod.instaPay]);
  }, skip: !CheckoutMethod.pickup.isConfirmed);

  test('manual transfer uses backend payment details without inventing a link',
      () async {
    final restaurant = _store(fields: {
      'instaPayNumber': _recipientNumber,
      'instaPayName': 'Test recipient',
    });
    final payee = restaurant.instaPay!;
    final orders = _Orders();
    final place = PlaceOrderUseCase(orders,
        ensureOpen: EnsureStoreOpenUseCase(
            GetStoreDetailsUseCase(_StoreDetails(restaurant))));
    CustomerOrder receipt(String recipient) => readOrder({
          ..._orderJson(),
          'instaPayNumber': recipient,
          'instaPayName': 'Test recipient',
          'instaPayPaymentLink': null,
        });

    orders.receipt = receipt(_recipientNumber);
    final order = await place(CheckoutMethod.pickup,
        paymentMethod: PaymentMethod.instaPay,
        storeId: _storeId,
        instaPayDestination: payee);
    expect(payee.recipientName, 'Test recipient');
    expect(order.validInstaPayPayment?.destination.recipient, _recipientNumber);
    expect(order.validInstaPayPayment?.destination.link, isNull);
    expect(order.validInstaPayPayment?.amountToCopy, '125.50');
    expect(orders.payments, [PaymentMethod.instaPay]);

    // Mismatched recipient details from backend: order is still InstaPay but
    // details are not trustworthy for launching; do not synthesize a link.
    orders.receipt = receipt('01200000002');
    final mismatched = await place(CheckoutMethod.pickup,
        paymentMethod: PaymentMethod.instaPay,
        storeId: _storeId,
        instaPayDestination: payee);
    expect(mismatched.paymentMethod, PaymentMethod.instaPay);
    expect(
        mismatched.validInstaPayPayment?.destination.matchesTransfer(payee),
        isFalse);
    expect(mismatched.validInstaPayPayment?.destination.link, isNull);
    expect(orders.payments, [PaymentMethod.instaPay, PaymentMethod.instaPay]);
  }, skip: !CheckoutMethod.pickup.isConfirmed);

  test('checkout sends the correct payment method as an integer', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
    addTearDown(() => dio.close(force: true));
    final remote = OrderRemoteDataSource(DioClient(_Session(), dio: dio));
    final calls = <RequestOptions>[];
    dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      calls.add(request);
      handler.resolve(Response(
          requestOptions: request,
          statusCode: 200,
          data: {'isSucceeded': true, 'data': _orderJson(paymentMethod: 0)}));
    }));

    await remote.checkout(orderType: 0, paymentMethod: 0);
    await remote.checkout(orderType: 0, paymentMethod: 1);
    expect(calls.map((call) => call.path), everyElement(ApiConstants.checkout));
    expect(calls.map((call) => call.extra[RetryInterceptor.disableKey]),
        everyElement(isTrue));
    expect(calls.first.data, {'orderType': 0, 'paymentMethod': 0});
    expect(calls.last.data, {'orderType': 0, 'paymentMethod': 1});
    for (final call in calls) {
      final data = call.data as Map;
      expect(data.containsKey('payWithInstaPay'), isFalse);
      expect(data.containsKey('offerId'), isFalse);
    }
  });
}
