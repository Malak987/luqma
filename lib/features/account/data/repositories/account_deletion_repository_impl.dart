import 'package:dio/dio.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/network/api_constants.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/network/retry_interceptor.dart';
import '../../domain/repositories/account_deletion_repository.dart';

class AccountDeletionRepositoryImpl implements AccountDeletionRepository {
  const AccountDeletionRepositoryImpl(this._client);
  final DioClient _client;

  @override
  Future<void> deleteCurrentAccount(String sessionToken) async {
    try {
      final response = await _client.dio.delete<Object?>(
        ApiConstants.deleteAccount,
        options: Options(extra: {
          DioClient.requiresAuthenticationExtraKey: true,
          DioClient.expectedAuthTokenExtraKey: sessionToken,
          RetryInterceptor.disableKey: true,
        }),
      );
      final data = response.data;
      if (response.statusCode != 200 || (data is Map && data['isSucceeded'] == false)) {
        throw const FailureException(Failure(FailureCode.unknown));
      }
    } on DioException catch (error) {
      final code = switch (error.response?.statusCode) {
        401 || 403 => FailureCode.invalidCredentials,
        400 || 409 || 422 => FailureCode.validation,
        _ => FailureCode.network,
      };
      throw FailureException(Failure(code));
    }
  }
}
