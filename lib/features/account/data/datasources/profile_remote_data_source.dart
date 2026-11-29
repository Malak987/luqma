import 'package:dio/dio.dart';

import '../../../../../core/error/failures.dart';
import '../../../../../core/network/api_constants.dart';
import '../../../../../core/network/dio_client.dart';
import '../models/profile_envelope_model.dart';
import '../models/profile_failure_parser.dart';
import '../models/profile_model.dart';
import '../models/update_profile_request_model.dart';

abstract interface class ProfileRemoteDataSource {
  Future<ProfileModel> getProfile();

  Future<void> updateProfile(UpdateProfileRequestModel request);
}

class ProfileRemoteDataSourceImpl implements ProfileRemoteDataSource {
  const ProfileRemoteDataSourceImpl(this._dioClient);

  final DioClient _dioClient;

  /// Both endpoints are verified to answer `401` without a valid bearer token,
  /// so the stored token is always attached. `DioClient` strips any
  /// `Authorization` header when the flag is absent, which is why it is set
  /// explicitly here rather than relying on the default.
  Options get _authenticatedOptions => Options(
        extra: <String, dynamic>{
          DioClient.requiresAuthenticationExtraKey: true,
        },
      );

  @override
  Future<ProfileModel> getProfile() async {
    try {
      final response = await _dioClient.dio.get<Object?>(
        ApiConstants.getProfile,
        options: _authenticatedOptions,
      );

      final envelope = ProfileEnvelopeModel.fromJson(
        response.data,
        description: 'GetProfile response envelope',
        requireProfile: true,
      );

      if (!envelope.isSucceeded || envelope.data == null) {
        throw RemoteException(
          code: FailureCode.validation,
          message: envelope.message ?? 'Profile could not be loaded',
        );
      }

      return envelope.data!;
    } on DioException catch (error) {
      throw _mapDioException(error, 'Load profile');
    } on RemoteException {
      rethrow;
    } on FormatException {
      throw const RemoteException(
        code: FailureCode.unknown,
        message: 'Invalid profile response',
      );
    }
  }

  @override
  Future<void> updateProfile(UpdateProfileRequestModel request) async {
    try {
      final response = await _dioClient.dio.put<Object?>(
        ApiConstants.updateProfile,
        data: request.toJson(),
        options: _authenticatedOptions,
      );

      final envelope = ProfileEnvelopeModel.fromJson(
        response.data,
        description: 'UpdateProfile response envelope',
      );

      // A 200 that still reports failure has not been observed, but the
      // envelope carries the flag so it is honoured if it happens. The success
      // payload is `data: ""`, so nothing is parsed out of it.
      if (!envelope.isSucceeded) {
        throw RemoteException(
          code: FailureCode.validation,
          message: envelope.message ?? 'Profile could not be updated',
        );
      }
    } on DioException catch (error) {
      throw _mapDioException(error, 'Update profile');
    } on RemoteException {
      rethrow;
    } on FormatException {
      throw const RemoteException(
        code: FailureCode.unknown,
        message: 'Invalid profile update response',
      );
    }
  }

  RemoteException _mapDioException(DioException error, String operation) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
      case DioExceptionType.connectionError:
      case DioExceptionType.badCertificate:
        return const RemoteException(
          code: FailureCode.network,
          message: 'Network request failed',
        );

      case DioExceptionType.badResponse:
        // The backend answers every rejection with HTTP 400 and an Arabic
        // message in the body. That message is the only description of the
        // failure, so it is recovered and shown.
        final message = ProfileFailureParser.parse(error.response?.data);
        return RemoteException(
          code: _codeForStatusCode(error.response?.statusCode),
          message: message ?? '$operation request failed',
        );

      case DioExceptionType.cancel:
      case DioExceptionType.unknown:
        return RemoteException(
          code: FailureCode.unknown,
          message: '$operation request failed',
        );
    }
  }

  FailureCode _codeForStatusCode(int? statusCode) {
    if (statusCode == 400) {
      return FailureCode.validation;
    }
    if (statusCode == 401 || statusCode == 403) {
      return FailureCode.invalidCredentials;
    }
    return FailureCode.unknown;
  }
}
