import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/error/failures.dart';
import 'package:luqma_app/core/network/dio_client.dart';
import 'package:luqma_app/core/network/retry_interceptor.dart';
import 'package:luqma_app/core/storage/secure_storage_service.dart';
import 'package:luqma_app/features/orders/data/order_remote_data_source.dart';

class _Storage extends Fake implements SecureStorageService {
  @override
  Future<String?> getToken() async => 'token';

  @override
  Future<String?> getUserId() async => 'user';
}

void main() {
  test('429 is not retried and checkout maps it without a second POST', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
    addTearDown(() => dio.close(force: true));
    var posts = 0;
    dio.interceptors.add(RetryInterceptor(dio: dio, delayFor: (_) => Duration.zero));
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      posts++;
      handler.reject(DioException(
        requestOptions: options,
        type: DioExceptionType.badResponse,
        response: Response<Object?>(
          requestOptions: options,
          statusCode: 429,
          headers: Headers.fromMap(const <String, List<String>>{
            'retry-after': <String>['2'],
          }),
          data: const <String, Object>{'message': 'slow down'},
        ),
      ));
    }));
    final remote = OrderRemoteDataSource(DioClient(_Storage(), dio: dio));

    final error = await remote
        .checkout(orderType: 2, paymentMethod: 0, addressId: 'address-1')
        .then<Object?>((_) => null, onError: (Object error) => error);

    expect(posts, 1);
    expect(error, isA<FailureException>());
    final failure = (error! as FailureException).failure;
    expect(failure.code, FailureCode.network);
    expect(failure.backendCode, 'rate_limited');
    expect(failure.retryAfter, const Duration(seconds: 2));
  });
}
