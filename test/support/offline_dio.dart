import 'package:dio/dio.dart';
import 'package:luqma_app/core/di/service_locator.dart';
import 'package:luqma_app/core/network/api_constants.dart';
import 'package:luqma_app/core/network/dio_client.dart';
import 'package:luqma_app/core/storage/secure_storage_service.dart';

/// Keep widget tests with a real app shell independent of HTTP and retry timers.
void registerOfflineDio() {
  sl.registerLazySingleton<DioClient>(() {
    final dio = Dio(BaseOptions(baseUrl: ApiConstants.baseUrl));
    dio.interceptors.add(InterceptorsWrapper(
      onRequest: (request, handler) => handler.reject(DioException(
        requestOptions: request,
        type: DioExceptionType.connectionError,
      )),
    ));
    return DioClient(sl<SecureStorageService>(), dio: dio);
  }, dispose: (client) => client.dio.close(force: true));
}
