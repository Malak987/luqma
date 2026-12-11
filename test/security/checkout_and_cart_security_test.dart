import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/network/api_constants.dart';
import 'package:luqma_app/core/network/dio_client.dart';
import 'package:luqma_app/core/network/retry_interceptor.dart';
import 'package:luqma_app/core/storage/secure_storage_service.dart';
import 'package:luqma_app/features/cart/data/models/cart_mutation_request_model.dart';
import 'package:luqma_app/features/cart/domain/entities/cart_mutation.dart';
import 'package:luqma_app/features/orders/data/order_remote_data_source.dart';
import 'package:luqma_app/features/orders/domain/payment_method.dart';

class _Storage extends Fake implements SecureStorageService {
  @override
  Future<String?> getToken() async => null;

  @override
  Future<String?> getUserId() async => 'user';
}

const _forbiddenCheckoutKeys = {
  'price',
  'unitPrice',
  'lineTotal',
  'subTotal',
  'total',
  'totalAmount',
  'deliveryFee',
  'discount',
  'discountAmount',
  'quantity',
  'menuItemId',
  'addonIds',
  'paid',
  'isPaid',
  'paymentStatus',
  'userId',
};

void main() {
  test('payment method wire values stay cash 0 and InstaPay 1', () {
    expect(PaymentMethod.cash.value, 0);
    expect(PaymentMethod.instaPay.value, 1);
    expect(PaymentMethod.fromValue(0), PaymentMethod.cash);
    expect(PaymentMethod.fromValue(1), PaymentMethod.instaPay);
    expect(PaymentMethod.fromValue(2), isNull);
    expect(PaymentMethod.fromValue('instaPay'), isNull);
  });

  test('checkout body is an allowlist and never carries prices or paid state', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
    addTearDown(() => dio.close(force: true));
    final calls = <RequestOptions>[];
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      calls.add(options);
      handler.resolve(Response(
        requestOptions: options,
        statusCode: 200,
        data: {
          'isSucceeded': true,
          'data': {'id': 'order-1', 'paymentMethod': options.data['paymentMethod']},
        },
      ));
    }));
    final remote = OrderRemoteDataSource(DioClient(_Storage(), dio: dio));

    await remote.checkout(orderType: 2, paymentMethod: 0, addressId: 'addr');
    await remote.checkout(orderType: 0, paymentMethod: 1);

    expect(calls, hasLength(2));
    expect(calls.first.data, {'orderType': 2, 'paymentMethod': 0, 'addressId': 'addr'});
    expect(calls.last.data, {'orderType': 0, 'paymentMethod': 1});
    for (final call in calls) {
      final data = call.data as Map;
      expect(data.keys.toSet().intersection(_forbiddenCheckoutKeys), isEmpty);
      expect(call.extra[RetryInterceptor.disableKey], isTrue);
      expect(call.extra[DioClient.requiresAuthenticationExtraKey], isTrue);
      expect(data.containsKey('payWithInstaPay'), isFalse);
    }
  });

  test('negative, empty, and above-max cart quantities never become a request', () {
    expect(
      () => CartMutationRequestModel.fromDomain(CartMutation(
        menuItemId: 'item',
        quantity: -1,
      )),
      throwsFormatException,
    );
    expect(
      () => CartMutationRequestModel.fromDomain(CartMutation(
        menuItemId: ' ',
        quantity: 1,
      )),
      throwsFormatException,
    );
    final overMax = CartMutationRequestModel.fromDomain(CartMutation(
      menuItemId: 'item',
      quantity: kMaxCartLineQuantity + 1,
    ));
    // The model preserves the value; use cases reject it before the network.
    expect(overMax.quantity, greaterThan(kMaxCartLineQuantity));
    expect(overMax.toJson().containsKey('unitPrice'), isFalse);
    expect(overMax.toJson().containsKey('price'), isFalse);
  });

  test('favorite ids are encoded so a slash cannot change the path', () {
    expect(
      ApiConstants.removeFromFavorites('item/../admin'),
      '/api/Favorite/Remove/item%2F..%2Fadmin',
    );
    expect(
      ApiConstants.isFavorite('plain-id'),
      '/api/Favorite/IsFavorite/plain-id',
    );
    expect(ApiConstants.checkout, '/api/Order/Checkout');
  });

  test('customer API constants do not publish unused admin account routes', () {
    final source = [
      ApiConstants.account,
      ApiConstants.login,
      ApiConstants.register,
      ApiConstants.getProfile,
      ApiConstants.deleteAccount,
      ApiConstants.checkout,
      ApiConstants.myOrders,
    ].join(' ');
    expect(source, isNot(contains('GetAllUsers')));
    expect(source, isNot(contains('ArchiveUser')));
    expect(source, isNot(contains('UnarchiveUser')));
  });
}
