import 'dart:async';

import 'package:dio/dio.dart';

import '../../../../core/utils/diagnostic_log.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/cache/public_catalog_cache.dart';
import '../../../../core/network/api_constants.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/network/inflight_request_gate.dart';
import '../../domain/queries/store_query.dart';
import '../models/cuisine_model.dart';
import '../models/cuisine_response_model.dart';
import '../models/store_page_model.dart';

abstract interface class StoreDiscoveryRemoteDataSource {
  Future<List<CuisineModel>> getActiveCuisines({String? mainCategoryId});
  Future<StorePageModel> getStores(StoreQuery query);
}

class StoreDiscoveryRemoteDataSourceImpl
    implements StoreDiscoveryRemoteDataSource {
  StoreDiscoveryRemoteDataSourceImpl(this._client,
      {InFlightRequestGate? reads, PublicCatalogCache? cache})
      : _reads = reads ?? publicCatalogReads, _cache = cache;
  final DioClient _client;
  final InFlightRequestGate _reads;
  final PublicCatalogCache? _cache;

  @override
  Future<List<CuisineModel>> getActiveCuisines({String? mainCategoryId}) => _get(
        ApiConstants.getAllCuisines,
        <String, Object>{
          'onlyActive': true,
          if (mainCategoryId != null && mainCategoryId.trim().isNotEmpty)
            'mainCategoryId': mainCategoryId.trim(),
        },
        (data) => CuisineResponseModel.fromJson(data).items,
      );

  @override
  Future<StorePageModel> getStores(StoreQuery query) => _get(
        ApiConstants.getAllStores,
        <String, Object>{
          'mainCategoryId': query.mainCategoryId,
          'isActive': true,
          'pageNumber': query.pageNumber,
          'pageSize': query.pageSize,
          if (query.cuisineId != null) 'cuisineId': query.cuisineId!,
          if (query.openNowOnly) 'isOpenNow': true,
          if (query.origin case final origin?) ...{
            'latitude': origin.latitude,
            'longitude': origin.longitude,
          },
        },
        StorePageModel.fromJson,
      );

  Future<T> _get<T>(
      String path, Map<String, Object> query, T Function(Object?) parse) async {
    final key = catalogReadKey(path, query);
    final cache = _cache;
    try {
      if (cache != null && query['isOpenNow'] != true) {
        return await cache.read(
          key: key,
          freshness: path == ApiConstants.getAllCuisines
              ? const Duration(hours: 24) : const Duration(minutes: 5),
          refreshInBackground: true,
          parse: parse,
          cacheable: (body, value) => PublicCatalogCache.completeCollection(
              body, value is List ? value.length : (value as StorePageModel).items.length),
          fetch: (cached) => _client.dio.get<Object?>(path,
              queryParameters: query,
              options: PublicCatalogCache.validators(cached)),
        );
      }
      return await _reads.share(key, () async {
        final response =
            await _client.dio.get<Object?>(path, queryParameters: query);
        return parse(response.data);
      });
    } on TimeoutException {
      throw const RemoteException(
          code: FailureCode.network, message: 'Catalog read timed out');
    } on DioException catch (error) {
      logDiagnostic(
        () => '[catalog] GET $path -> ${error.type} '
            'status=${error.response?.statusCode}',
      );
      throw _mapDioException(error);
    } on RemoteException {
      rethrow;
    } on FormatException catch (error) {
      logDiagnostic(() => '[catalog] parse error on $path');
      throw RemoteException(
        code: FailureCode.unknown,
        message: 'Invalid catalog response: ${error.message}',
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
            message: 'Catalog network request failed');
      case DioExceptionType.badResponse:
        final status = error.response?.statusCode;
        return RemoteException(
          code: status == 400
              ? FailureCode.validation
              : status == 401 || status == 403
                  ? FailureCode.invalidCredentials
                  : FailureCode.unknown,
          message: 'Catalog request failed',
        );
      case DioExceptionType.cancel:
      case DioExceptionType.unknown:
        return const RemoteException(
            code: FailureCode.unknown, message: 'Catalog request failed');
    }
  }
}
