import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/error/failures.dart';
import 'package:luqma_app/core/network/api_constants.dart';
import 'package:luqma_app/core/network/dio_client.dart';
import 'package:luqma_app/core/network/retry_interceptor.dart';
import 'package:luqma_app/features/orders/data/order_remote_data_source.dart';

class _Client extends Fake implements DioClient {
  @override
  final Dio dio = Dio();
}

void main() {
  for (final path in [ApiConstants.myOrders, ApiConstants.storeTables, ApiConstants.checkout]) {
    final read = path != ApiConstants.checkout;
    for (final status in [401, 403]) {
      final shouldProbe = read && status == 401;
      for (final probeResult in shouldProbe ? ['ok', 'denied', 'rejected', 'offline'] : ['unused']) {
        test('$path HTTP $status with probe $probeResult', () async {
          final client = _Client();
          addTearDown(() => client.dio.close());
          final requests = <RequestOptions>[];
          client.dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
            requests.add(options);
            if (options.path == ApiConstants.getMyCart && probeResult != 'denied') {
              if (probeResult == 'offline') {
                handler.reject(DioException(requestOptions: options, type: DioExceptionType.connectionError));
                return;
              }
              handler.resolve(Response<Object?>(requestOptions: options, statusCode: 200,
                data: {'isSucceeded': probeResult == 'ok', 'data': {'items': []}},
              ));
              return;
            }
            handler.reject(DioException(requestOptions: options, type: DioExceptionType.badResponse,
              response: Response<Object?>(requestOptions: options, statusCode: status)));
          }));
          final source = OrderRemoteDataSource(client);
          final future = switch (path) {
            ApiConstants.storeTables => source.tables('store'),
            ApiConstants.myOrders => source.myOrders(pageNumber: 1),
            _ => source.checkout(orderType: 0, paymentMethod: 0),
          };
          await expectLater(future, throwsA(isA<FailureException>().having(
            (e) => e.failure.code, 'code',
            probeResult == 'ok' ? FailureCode.network : FailureCode.invalidCredentials,
          )));
          expect(requests.map((r) => r.path), [path, if (shouldProbe) ApiConstants.getMyCart]);
          expect(requests.every((r) => r.extra[DioClient.requiresAuthenticationExtraKey] == true), isTrue);
          if (shouldProbe || !read) {
            expect(requests.last.extra[RetryInterceptor.disableKey], isTrue);
          }
        });
      }
    }
  }
}
