import 'package:dio/dio.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/network/api_constants.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/network/retry_interceptor.dart';
import '../models/address_model.dart';
import '../models/address_response_envelope_model.dart';
import '../models/create_address_request_model.dart';
import '../models/update_address_request_model.dart';

abstract interface class AddressRemoteDataSource {
  Future<List<AddressModel>> getMyAddresses();

  Future<void> createAddress(CreateAddressRequestModel request);
  Future<void> deleteAddress(String id);

  /// Replaces the address with [id] and returns the updated record.
  ///
  /// The address ID comes from the user's selection, never from a constant.
  Future<AddressModel> updateAddress(
    String id,
    UpdateAddressRequestModel request,
  );
}

class AddressRemoteDataSourceImpl implements AddressRemoteDataSource {
  const AddressRemoteDataSourceImpl(this._dioClient);

  final DioClient _dioClient;

  Options get _authenticatedOptions => Options(
        extra: <String, dynamic>{
          DioClient.requiresAuthenticationExtraKey: true,
        },
      );

  @override
  Future<List<AddressModel>> getMyAddresses() async {
    try {
      final response = await _dioClient.dio.get<Object?>(
        ApiConstants.getMyAddresses,
        options: _authenticatedOptions,
      );

      final envelope = AddressResponseEnvelopeModel.fromJson(response.data);
      _throwIfUnsuccessful(envelope, 'GetMyAddresses');

      final data = envelope.data;
      if (data is! List<Object?>) {
        throw const FormatException(
          'Address GetMyAddresses data must be a list',
        );
      }

      return data
          .map<AddressModel>(AddressModel.fromJson)
          .toList(growable: false);
    } on DioException catch (error) {
      throw _mapDioException(error);
    } on RemoteException {
      rethrow;
    } on FormatException {
      throw const RemoteException(
        code: FailureCode.unknown,
        message: 'Invalid GetMyAddresses response',
      );
    }
  }

  @override
  Future<void> createAddress(CreateAddressRequestModel request) async {
    try {
      final response = await _dioClient.dio.post<Object?>(
        ApiConstants.createAddress,
        data: request.toJson(),
        options: _authenticatedOptions,
      );

      final envelope = AddressResponseEnvelopeModel.fromJson(response.data);
      _throwIfUnsuccessful(envelope, 'Create address');

      // The repository contains no confirmed Create success payload schema.
      // Validate the shared envelope, but deliberately do not infer a returned
      // Address from its operation-specific `data` value.
    } on DioException catch (error) {
      throw _mapDioException(error);
    } on RemoteException {
      rethrow;
    } on FormatException {
      throw const RemoteException(
        code: FailureCode.unknown,
        message: 'Invalid Create address response',
      );
    }
  }

  @override
  Future<AddressModel> updateAddress(
    String id,
    UpdateAddressRequestModel request,
  ) async {
    final addressId = id.trim();
    if (addressId.isEmpty) {
      throw const RemoteException(
        code: FailureCode.validation,
        message: 'Address id is required',
      );
    }

    try {
      final response = await _dioClient.dio.put<Object?>(
        ApiConstants.updateAddress(addressId),
        data: request.toJson(),
        options: _authenticatedOptions,
      );

      final envelope = AddressResponseEnvelopeModel.fromJson(response.data);
      // A 2xx status alone is not success: the envelope decides.
      _throwIfUnsuccessful(envelope, 'Update address');

      final updated = AddressModel.fromJson(envelope.data);
      if (updated.id != addressId) {
        throw const FormatException(
          'Update address response returned a different address',
        );
      }
      return updated;
    } on DioException catch (error) {
      throw _mapDioException(error);
    } on RemoteException {
      rethrow;
    } on FormatException {
      throw const RemoteException(
        code: FailureCode.unknown,
        message: 'Invalid Update address response',
      );
    }
  }

  @override
  Future<void> deleteAddress(String id) async {
    try {
      final result = await _dioClient.dio.delete<Object?>(
        ApiConstants.deleteAddress(id),
        options: Options(extra: {
          DioClient.requiresAuthenticationExtraKey: true,
          RetryInterceptor.disableKey: true,
        }),
      );
      if (result.statusCode == 204) return;
      final data = result.data;
      if (data is Map && data['isSucceeded'] == true) return;
      if ((data == null || data == '') && result.statusCode == 200) {
        final addresses = await getMyAddresses();
        if (!addresses.any((address) => address.id.toLowerCase() == id.toLowerCase())) return;
      }
      throw RemoteException(code: FailureCode.validation,
        message: _responseMessage(data) ?? 'Could not verify address deletion');
    } on DioException catch (error) {
      throw _mapDioException(error);
    }
  }

  void _throwIfUnsuccessful(
    AddressResponseEnvelopeModel envelope,
    String operation,
  ) {
    if (!envelope.isSucceeded) {
      throw RemoteException(
        code: FailureCode.validation,
        message: envelope.message.isEmpty
            ? '$operation request was not successful'
            : envelope.message,
      );
    }
  }

  RemoteException _mapDioException(DioException error) {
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
        return RemoteException(
          code: _failureCodeForStatus(error.response?.statusCode),
          message: _responseMessage(error.response?.data) ??
              'Address request failed',
        );

      case DioExceptionType.cancel:
      case DioExceptionType.unknown:
        return const RemoteException(
          code: FailureCode.unknown,
          message: 'Address request failed',
        );
    }
  }

  FailureCode _failureCodeForStatus(int? statusCode) {
    if (statusCode == 400) {
      return FailureCode.validation;
    }
    if (statusCode == 401 || statusCode == 403) {
      return FailureCode.invalidCredentials;
    }
    return FailureCode.unknown;
  }

  String? _responseMessage(Object? body) {
    if (body is Map<Object?, Object?>) {
      final message = body['message'];
      if (message is String && message.trim().isNotEmpty) {
        return message.trim();
      }
    }
    return null;
  }
}
