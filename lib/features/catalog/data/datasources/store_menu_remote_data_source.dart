import 'dart:async';

import 'package:dio/dio.dart';

import '../../../../core/utils/diagnostic_log.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/cache/public_catalog_cache.dart';
import '../../../../core/network/api_constants.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/network/inflight_request_gate.dart';
import '../../domain/queries/menu_item_query.dart';
import '../../domain/queries/catalog_identifiers.dart';
import '../models/menu_category_model.dart';
import '../models/menu_category_response_model.dart';
import '../models/menu_item_page_model.dart';

abstract interface class StoreMenuRemoteDataSource {
  Future<List<MenuCategoryModel>> getActiveCategories(String storeId);
  Future<MenuItemPageModel> getItems(MenuItemQuery query);
}

class StoreMenuRemoteDataSourceImpl implements StoreMenuRemoteDataSource {
  StoreMenuRemoteDataSourceImpl(this._client,
      {InFlightRequestGate? reads, PublicCatalogCache? cache})
      : _reads = reads ?? publicCatalogReads, _cache = cache;
  final DioClient _client;
  final InFlightRequestGate _reads;
  final PublicCatalogCache? _cache;

  @override
  Future<List<MenuCategoryModel>> getActiveCategories(String storeId) async {
    final id = storeId.trim().toLowerCase();
    if (!isCatalogId(id)) {
      throw const RemoteException(
          code: FailureCode.validation, message: 'A valid store ID is required');
    }
    return _get(
      ApiConstants.getAllMenuCategories,
      {'storeId': id, 'onlyActive': true},
      (data) => MenuCategoryResponseModel.fromJson(data).items,
    );
  }

  @override
  Future<MenuItemPageModel> getItems(MenuItemQuery query) {
    final filters = query.filters;
    final search = filters.search?.trim();
    return _get(
        ApiConstants.getAllMenuItems,
        <String, Object>{
          if (query.storeId.isNotEmpty) 'storeId': query.storeId,
          'isActive': true,
          'pageNumber': query.pageNumber, 'pageSize': query.pageSize,
          if (filters.menuCategoryId != null)
            'menuCategoryId': filters.menuCategoryId!,
          if (search != null && search.isNotEmpty) 'search': search,
          if (filters.minPrice != null) 'minPrice': filters.minPrice!,
          if (filters.maxPrice != null) 'maxPrice': filters.maxPrice!,
          if (filters.saleOnly) 'onSale': true,
          // Accepted sortBy values are not verified, so none are sent.
        },
        MenuItemPageModel.fromJson);
  }

  Future<T> _get<T>(
      String path, Map<String, Object> query, T Function(Object?) parse) async {
    final key = catalogReadKey(path, query);
    final cache = _cache;
    try {
      if (cache != null && query['storeId'] != null) {
        return await cache.read(
          key: key,
          freshness: const Duration(minutes: 5),
          refreshInBackground: path == ApiConstants.getAllMenuItems,
          parse: parse,
          cacheable: (body, value) => PublicCatalogCache.completeCollection(
              body, value is List ? value.length : (value as MenuItemPageModel).items.length),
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
      throw _mapError(error);
    } on RemoteException {
      rethrow;
    } on FormatException catch (error) {
      logDiagnostic(() => '[catalog] parse error on $path');
      throw RemoteException(
          code: FailureCode.unknown,
          message: 'Invalid menu response: ${error.message}');
    }
  }

  RemoteException _mapError(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
      case DioExceptionType.connectionError:
      case DioExceptionType.badCertificate:
        return const RemoteException(
            code: FailureCode.network, message: 'Menu network request failed');
      case DioExceptionType.badResponse:
        final status = error.response?.statusCode;
        return RemoteException(
            code: status == 400
                ? FailureCode.validation
                : status == 401 || status == 403
                    ? FailureCode.invalidCredentials
                    : FailureCode.unknown,
            message: 'Menu request failed');
      case DioExceptionType.cancel:
      case DioExceptionType.unknown:
        return const RemoteException(
            code: FailureCode.unknown, message: 'Menu request failed');
    }
  }
}
