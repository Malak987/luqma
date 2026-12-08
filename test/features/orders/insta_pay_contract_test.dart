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
import 'package:luqma_app/features/orders/domain/insta_pay_payment.dart';
import 'package:luqma_app/features/orders/domain/order_repository.dart';

const _developmentLink = 'https://ipn.eg/S/test_diner/instapay/Test1';
const _otherStoreLink = 'https://ipn.eg/S/fake_diner/instapay/Test2';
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

Map<String, Object?> _pendingPayment() => {
      'storeId': _storeId,
      'status': 'pending',
      'currency': 'EGP',
      'amountMinor': 12550,
      'link': _developmentLink,
      'recipient': 'test_diner@instapay',
    };

Map<String, Object?> _orderJson() => {
      'id': 'order-1',
      'userId': 'customer-1',
      'storeId': _storeId,
      'status': 0,
      'totalAmount': 125.5,
      'instaPayPayment': _pendingPayment(),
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
  final payments = <bool>[];
  CustomerOrder receipt = readOrder(_orderJson());

  @override
  Future<CustomerOrder> checkout({
    required CheckoutMethod method,
    String? addressId,
    String? tableId,
    String? offerId,
    String? notes,
    bool payWithInstaPay = false,
  }) async {
    payments.add(payWithInstaPay);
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
      'instaPayCheckoutEnabled': true,
      'instaPayPaymentLink': _developmentLink,
      'instaPayNumber': 'test_diner@instapay',
      'isPickup': true,
      'isDineIn': false,
      'isDelivery': false,
    }).withDistanceKm(2.5);
    final second = _store(id: _otherStoreId, fields: {
      'instaPayCheckoutEnabled': true,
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
    expect(_store(fields: {'instaPayNumber': '01000000001'}).instaPay, isNull);
    expect(_store(fields: {'instaPayPaymentLink': _developmentLink}).instaPay,
        isNull);
    expect(
        _store(fields: {
          'instaPayCheckoutEnabled': true,
          'instaPayPaymentLink': _developmentLink,
          'instaPayNumber': 'fake_diner@instapay',
        }).instaPay,
        isNull);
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

  test('an own-store pending receipt is the source of the precise amount', () {
    final order = readOrder(_orderJson());
    expect(order.validInstaPayPayment?.amountToCopy, '125.50');
    expect(order.validInstaPayPayment?.status, InstaPayStatus.pending);
    final verified = readOrder({
      ..._orderJson(),
      'instaPayPayment': {
        ..._pendingPayment(),
        'status': 'verified',
      }
    });
    expect(verified.validInstaPayPayment?.status, InstaPayStatus.verified);
    for (final overrides in [
      {'userId': null},
      {'totalAmount': 125.51},
      {'totalAmount': 125.501},
      {
        'instaPayPayment': {..._pendingPayment(), 'storeId': _otherStoreId}
      },
      {
        'instaPayPayment': {
          ..._pendingPayment(),
          'recipient': 'fake_diner@instapay'
        }
      },
      {
        'instaPayPayment': {..._pendingPayment(), 'currency': 'USD'}
      },
      {
        'instaPayPayment': {..._pendingPayment(), 'status': 'paid'}
      },
    ]) {
      expect(readOrder({..._orderJson(), ...overrides}).validInstaPayPayment,
          isNull);
    }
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
      'instaPayCheckoutEnabled': true,
      'instaPayPaymentLink': _developmentLink,
    }));
    final place = PlaceOrderUseCase(orders,
        ensureOpen: EnsureStoreOpenUseCase(GetStoreDetailsUseCase(details)));
    await expectLater(
        place(CheckoutMethod.pickup,
            storeId: _storeId,
            instaPay: InstaPayDestination.tryParse(_otherStoreLink)),
        _failure(FailureCode.validation, 'instapay_unavailable'));
    expect(orders.payments, isEmpty);

    final payee = InstaPayDestination.tryParse(_developmentLink)!;
    final receipt =
        await place(CheckoutMethod.pickup, storeId: _storeId, instaPay: payee);
    expect(receipt.validInstaPayPayment?.status, InstaPayStatus.pending);
    expect(orders.payments, [true]);

    orders.receipt = readOrder({..._orderJson(), 'instaPayPayment': null});
    await expectLater(
        place(CheckoutMethod.pickup, storeId: _storeId, instaPay: payee),
        _failure(FailureCode.unknown));
    expect(orders.payments, [true, true]);
  }, skip: !CheckoutMethod.pickup.isConfirmed);

  test('cash payload is unchanged and InstaPay sends no client payment data',
      () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
    addTearDown(() => dio.close(force: true));
    final remote = OrderRemoteDataSource(DioClient(_Session(), dio: dio));
    final calls = <RequestOptions>[];
    dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      calls.add(request);
      handler.resolve(Response(
          requestOptions: request,
          statusCode: 200,
          data: {'isSucceeded': true, 'data': _orderJson()}));
    }));

    await remote.checkout(orderType: 0);
    await remote.checkout(orderType: 0, payWithInstaPay: true);
    expect(calls.map((call) => call.path), everyElement(ApiConstants.checkout));
    expect(calls.map((call) => call.extra[RetryInterceptor.disableKey]),
        everyElement(isTrue));
    expect(calls.first.data, {'orderType': 0});
    expect(calls.last.data, {'orderType': 0, 'paymentMethod': 'instaPay'});
  });
}
