import 'package:dio/dio.dart';

import '../../../core/error/failures.dart';
import '../../../core/network/api_constants.dart';
import '../../../core/network/dio_client.dart';
import '../../catalog/domain/queries/catalog_identifiers.dart';
import '../domain/store_offer.dart';
import '../domain/store_offers_repository.dart';

class StoreOffersRepositoryImpl implements StoreOffersRepository {
  const StoreOffersRepositoryImpl(this._client);
  final DioClient _client;

  @override
  Future<List<StoreOffer>> list({String? storeId}) async {
    final offers = <String, StoreOffer>{};
    var page = 1;
    while (true) {
      final data = await _get(ApiConstants.storeOffers, query: {
        'pageNumber': page,
        'pageSize': 20,
        'isActive': true,
        'isRunning': true,
        if (storeId != null) 'storeId': storeId,
      });
      final rows = data['items'];
      final totalPages = data['totalPages'];
      final hasNext = data['hasNextPage'];
      if (rows is! List || data['pageNumber'] != page ||
          totalPages is! int || hasNext is! bool ||
          (hasNext && page >= totalPages)) {
        throw const FailureException(Failure(FailureCode.unknown));
      }
      for (final row in rows) {
        try {
          final offer = _readOffer(row);
          offers[offer.id.toLowerCase()] = offer;
        } on FormatException {
          // Keep valid offers on the same page visible.
        }
      }
      if (!hasNext) return List.unmodifiable(offers.values);
      page++;
    }
  }

  @override
  Future<StoreOffer> getById(String id) async {
    final data = await _get(ApiConstants.storeOfferById(id));
    try {
      return _readOffer(data);
    } on FormatException {
      throw const FailureException(Failure(FailureCode.unknown));
    }
  }

  Future<Map<String, dynamic>> _get(String path, {Map<String, Object>? query}) async {
    try {
      final response = await _client.dio.get<Object?>(
        path,
        queryParameters: query,
        options: Options(extra: {DioClient.requiresAuthenticationExtraKey: true}),
      );
      final envelope = response.data;
      if (envelope is Map && envelope['isSucceeded'] == true &&
          envelope['data'] is Map<String, dynamic>) {
        return envelope['data'] as Map<String, dynamic>;
      }
      if (envelope is Map && envelope['isSucceeded'] == false) {
        throw const FailureException(Failure(FailureCode.validation,
            backendCode: 'offer_unavailable'));
      }
      throw const FailureException(Failure(FailureCode.unknown));
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (status == 404 || status == 400 || status == 410) {
        throw const FailureException(Failure(FailureCode.validation,
            backendCode: 'offer_unavailable'));
      }
      if (status == 401 || status == 403) {
        throw const FailureException(Failure(FailureCode.invalidCredentials));
      }
      throw const FailureException(Failure(FailureCode.network));
    }
  }
}

StoreOffer _readOffer(Object? value) {
  if (value is! Map) throw const FormatException('Invalid offer');
  String text(String key) {
    final field = value[key];
    return field is String ? field.trim() : '';
  }

  final id = text('id');
  final store = text('storeId');
  final start = DateTime.tryParse(text('startDate'));
  final end = DateTime.tryParse(text('endDate'));
  final discount = value['discountPercentage'];
  final remaining = value['remainingUsage'];
  if (!isCatalogId(id) || !isCatalogId(store) || start == null || end == null ||
      !end.isAfter(start) || discount is! num || !discount.isFinite ||
      discount < 0 || discount > 100 || (remaining != null && remaining is! int) ||
      value['isFreeDelivery'] is! bool || value['isActive'] is! bool ||
      value['isRunning'] is! bool) {
    throw const FormatException('Invalid offer fields');
  }
  return StoreOffer(
    id: id, storeId: store, storeNameAr: text('storeNameAr'),
    storeNameEn: text('storeNameEn'), titleAr: text('titleAr'),
    titleEn: text('titleEn'), startsAt: start, endsAt: end,
    discountPercentage: discount, isFreeDelivery: value['isFreeDelivery'] as bool,
    remainingUsage: remaining as int?, isActive: value['isActive'] as bool,
    isRunning: value['isRunning'] as bool,
  );
}
