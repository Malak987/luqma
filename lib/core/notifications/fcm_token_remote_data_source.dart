import 'package:dio/dio.dart';

import '../error/failures.dart';
import '../network/api_constants.dart';
import '../network/dio_client.dart';
import '../network/retry_interceptor.dart';

class FcmTokenRemoteDataSource {
  const FcmTokenRemoteDataSource(this._client);
  final DioClient _client;

  Future<void> save(String token, String sessionToken, CancelToken cancellation) async {
    try {
      final response = await _client.dio.put<Object?>(
        ApiConstants.saveFcmToken,
        data: {'token': token},
        cancelToken: cancellation,
        options: Options(extra: {
          DioClient.requiresAuthenticationExtraKey: true,
          DioClient.expectedAuthTokenExtraKey: sessionToken,
          RetryInterceptor.disableKey: true,
        }),
      );
      final data = response.data;
      if (data is Map && data['isSucceeded'] == false) {
        throw const FailureException(Failure(FailureCode.validation));
      }
    } on DioException catch (error) {
      final code = switch (error.response?.statusCode) {
        401 || 403 => FailureCode.invalidCredentials,
        400 || 422 => FailureCode.validation,
        _ => FailureCode.network,
      };
      // Avoid propagating Dio request metadata, which includes the FCM token.
      throw FailureException(Failure(code));
    }
  }
}
