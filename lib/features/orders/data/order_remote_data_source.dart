import 'package:dio/dio.dart';

import '../../../core/error/failures.dart';
import '../../../core/network/api_constants.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/network/retry_after.dart';
import '../../../core/network/retry_interceptor.dart';
import '../domain/customer_order.dart';
import 'order_mapper.dart';

class OrderRemoteDataSource {
  const OrderRemoteDataSource(this.client);
  final DioClient client;

  Future<CustomerOrder> checkout({
    required int orderType,
    required int paymentMethod,
    String? addressId,
    String? tableId,
    String? offerCode,
    String? notes,
    String? expectedUserId,
  }) => _request(
    () => client.dio.post<Object?>(ApiConstants.checkout,
      data: {
        'orderType': orderType,
        'paymentMethod': paymentMethod,
        if (addressId != null) 'addressId': addressId,
        if (tableId != null) 'tableId': tableId,
        if (offerCode != null && offerCode.trim().isNotEmpty)
          'offerCode': offerCode.trim(),
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
      options: Options(extra: {
        DioClient.requiresAuthenticationExtraKey: true,
        if (expectedUserId != null) DioClient.expectedUserIdExtraKey: expectedUserId,
        RetryInterceptor.disableKey: true,
      }),
    ), readOrder,
  );

  Future<void> rateStore(String storeId, int rating, String comment) => _request<void>(
    () => client.dio.post<Object?>('/api/Store/Rate/${Uri.encodeComponent(storeId)}',
      data: {'rating': rating, if (comment.trim().isNotEmpty) 'comment': comment.trim()},
      options: Options(extra: {
        DioClient.requiresAuthenticationExtraKey: true,
        RetryInterceptor.disableKey: true,
      }),
    ), (_) {},
  );

  Future<OrdersPage> myOrders({required int pageNumber, int? status}) =>
      _request(
        () => client.dio.get<Object?>(ApiConstants.myOrders,
          queryParameters: {
            'pageNumber': pageNumber, 'pageSize': 10,
            if (status != null) 'status': status,
          },
          options: Options(extra: {DioClient.requiresAuthenticationExtraKey: true}),
        ), (data) => readOrdersPage(data, pageNumber), checkSessionOn401: true,
      );

  Future<List<RestaurantTable>> tables(String storeId) => _request(
    () => client.dio.get<Object?>(ApiConstants.storeTables,
      queryParameters: {'storeId': storeId, 'isActive': true},
      options: Options(extra: {DioClient.requiresAuthenticationExtraKey: true}),
    ), (data) => readTables(data, storeId), checkSessionOn401: true,
  );

  Future<T> _request<T>(Future<Response<Object?>> Function() send,
      T Function(Object?) parse, {bool checkSessionOn401 = false}) async {
    try {
      final response = await send();
      final envelope = orderObject(response.data);
      if (envelope['isSucceeded'] == false) {
        throw _rejection(envelope);
      }
      if (envelope['isSucceeded'] != true) throw const FormatException();
      return parse(envelope['data']);
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (status == 401 && checkSessionOn401 && await _cartSessionIsValid()) {
        throw const FailureException(Failure(FailureCode.network));
      }
      if (status == 401 || status == 403) {
        throw const FailureException(Failure(FailureCode.invalidCredentials));
      }
      if (status == 400 || status == 409 || status == 422) {
        throw _rejection(error.response?.data);
      }
      if (status == 429) {
        throw FailureException(Failure(
          FailureCode.network,
          backendCode: 'rate_limited',
          retryAfter: retryAfterDelay(
            error.response?.headers.value('retry-after'),
          ),
        ));
      }
      throw const FailureException(Failure(FailureCode.network));
    } on FormatException {
      throw const FailureException(Failure(FailureCode.unknown));
    } on TypeError {
      throw const FailureException(Failure(FailureCode.unknown));
    }
  }

  Future<bool> _cartSessionIsValid() async {
    try {
      final response = await client.dio.get<Object?>(ApiConstants.getMyCart,
        options: Options(extra: {
          DioClient.requiresAuthenticationExtraKey: true,
          RetryInterceptor.disableKey: true,
        }),
      );
      final envelope = response.data;
      return response.statusCode == 200 && envelope is Map &&
          envelope['isSucceeded'] == true && envelope['data'] is Map;
    } on DioException {
      return false;
    }
  }

  FailureException _rejection(Object? data) {
    final message = data is Map ? data['message'] : null;
    return FailureException(Failure(FailureCode.validation,
        debugMessage: message is String && message.trim().isNotEmpty ? message.trim() : null));
  }
}
