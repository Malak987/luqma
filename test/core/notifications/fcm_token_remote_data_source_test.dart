import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/error/failures.dart';
import 'package:luqma_app/core/network/api_constants.dart';
import 'package:luqma_app/core/network/dio_client.dart';
import 'package:luqma_app/core/notifications/fcm_token_remote_data_source.dart';
import 'package:luqma_app/core/storage/secure_storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('FCM token PUT is pinned to the intended session', () async {
    FlutterSecureStorage.setMockInitialValues({'auth_token': 'session-a'});
    final dio = Dio(BaseOptions(baseUrl: ApiConstants.baseUrl));
    addTearDown(() => dio.close(force: true));
    final client = DioClient(SecureStorageService(const FlutterSecureStorage()), dio: dio);
    final source = FcmTokenRemoteDataSource(client);
    var calls = 0;
    dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      calls++;
      expect(request.method, 'PUT');
      expect(request.path, '/api/Account/SaveFcmToken');
      expect(request.headers['Authorization'], 'Bearer session-a');
      expect(request.data, {'token': 'device-token'});
      handler.resolve(Response(requestOptions: request, statusCode: 200,
        data: {'isSucceeded': true}));
    }));

    await source.save('device-token', 'session-a', CancelToken());
    FlutterSecureStorage.setMockInitialValues({'auth_token': 'session-b'});
    await expectLater(source.save('device-token', 'session-a', CancelToken()),
      throwsA(isA<FailureException>()));
    expect(calls, 1);
  });
}
