import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/error/failures.dart';
import 'package:luqma_app/core/network/api_constants.dart';
import 'package:luqma_app/core/network/dio_client.dart';
import 'package:luqma_app/core/storage/secure_storage_service.dart';
import 'package:luqma_app/features/offers/data/store_offers_repository_impl.dart';
import 'package:luqma_app/features/offers/domain/store_offers_repository.dart';
import 'package:luqma_app/features/orders/data/order_remote_data_source.dart';

const _offer = '00000000-0000-4000-8000-000000000001';
const _offerCode = 'OFFER-test-001';
const _store = '00000000-0000-4000-8000-000000000002';
const _otherStore = '00000000-0000-4000-8000-000000000003';

class _Storage extends SecureStorageService {
  _Storage() : super(const FlutterSecureStorage());

  @override
  Future<String?> getToken() async => 'fake-auth-token';
}

Map<String, Object?> _row({
  String id = _offer,
  String store = _store,
  String code = _offerCode,
  int? remaining = 5,
  Object? remainingUsageRaw,
  num discountPercentage = 20,
  bool isFreeDelivery = true,
  bool isActive = true,
  bool isRunning = true,
  String startDate = '2020-01-01T00:00:00Z',
  String endDate = '2099-01-01T00:00:00Z',
}) =>
    {
      'id': id,
      'storeId': store,
      'code': code,
      'storeNameAr': 'مطعم تجريبي',
      'storeNameEn': 'Test restaurant',
      'titleAr': 'عرض تجريبي',
      'titleEn': 'Test offer',
      'startDate': startDate,
      'endDate': endDate,
      'discountPercentage': discountPercentage,
      'isFreeDelivery': isFreeDelivery,
      'maxUsage': 100,
      'usedCount': 95,
      'remainingUsage': remainingUsageRaw ?? remaining,
      'isActive': isActive,
      'isRunning': isRunning,
      'createdDateTime': '2026-12-06T12:57:53.985883Z',
    };

DioClient _client(Object Function(RequestOptions) data) {
  final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
  addTearDown(() => dio.close(force: true));
  final client = DioClient(_Storage(), dio: dio);
  dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
    handler.resolve(Response<Object?>(
      requestOptions: options,
      statusCode: 200,
      data: {'isSucceeded': true, 'data': data(options)},
    ));
  }));
  return client;
}

void main() {
  test('offers use authenticated filters and read every advertised page',
      () async {
    final calls = <RequestOptions>[];
    final scopedRepository = StoreOffersRepositoryImpl(_client((request) {
      calls.add(request);
      final page = request.queryParameters['pageNumber'] as int;
      return {
        'items': page == 1
            ? [_row()]
            : [
                _row(store: _otherStore, id: _otherStore),
                <String, Object?>{'id': 'bad-row'}
              ],
        'pageNumber': page,
        'totalPages': 2,
        'hasNextPage': page == 1,
      };
    }));
    final result =
        await GetStoreOffersUseCase(scopedRepository)(storeId: _store);
    expect(result.single.discountPercentage, 20);
    expect(result.single.isFreeDelivery, isTrue);
    expect(result.single.code, _offerCode);
    expect(result.single.estimatedDiscount(125), 25);
    expect(calls.map((call) => call.path),
        [ApiConstants.storeOffers, ApiConstants.storeOffers]);
    expect(calls.first.headers['Authorization'], 'Bearer fake-auth-token');
    expect(calls.first.queryParameters, {
      'pageNumber': 1,
      'pageSize': 20,
      'isActive': true,
      'isRunning': true,
      'storeId': _store,
    });
  });

  test(
      'offer detail rejects an offer with no remaining uses or a different store',
      () async {
    for (final row in [_row(remaining: 0), _row(store: _otherStore)]) {
      RequestOptions? call;
      final repository = StoreOffersRepositoryImpl(_client((request) {
        call = request;
        return row;
      }));
      await expectLater(
        GetStoreOfferUseCase(repository)(_offer, storeId: _store),
        throwsA(isA<FailureException>().having(
            (error) => error.failure.backendCode, 'code', 'offer_unavailable')),
      );
      expect(call?.path, ApiConstants.storeOfferById(_offer));
    }
  });

  test('parses percentage, free delivery, and combined offers', () async {
    final repository = StoreOffersRepositoryImpl(_client((request) {
      final page = request.queryParameters['pageNumber'] as int;
      return {
        'items': page == 1
            ? [
                _row(
                    id: '00000000-0000-4000-8000-000000000011',
                    code: 'PCT15',
                    discountPercentage: 15,
                    isFreeDelivery: false),
                _row(
                    id: '00000000-0000-4000-8000-000000000012',
                    code: 'FREEDEL',
                    discountPercentage: 0,
                    isFreeDelivery: true),
                _row(
                    id: '00000000-0000-4000-8000-000000000013',
                    code: 'COMBO20',
                    discountPercentage: 20,
                    isFreeDelivery: true),
              ]
            : const <Object?>[],
        'pageNumber': page,
        'totalPages': 1,
        'hasNextPage': false,
      };
    }));

    final result = await GetStoreOffersUseCase(repository)(storeId: _store);
    expect(result.map((o) => o.code), ['PCT15', 'FREEDEL', 'COMBO20']);
    expect(result[0].discountPercentage, 15);
    expect(result[0].isFreeDelivery, isFalse);
    expect(result[1].discountPercentage, 0);
    expect(result[1].isFreeDelivery, isTrue);
    expect(result[2].discountPercentage, 20);
    expect(result[2].isFreeDelivery, isTrue);
  });

  test('rejects expired, future, inactive, and exhausted offers', () async {
    final now = DateTime.now();
    final expired = _row(
      id: '00000000-0000-4000-8000-000000000021',
      code: 'EXPIRED',
      startDate: now.subtract(const Duration(days: 10)).toUtc().toIso8601String(),
      endDate: now.subtract(const Duration(days: 1)).toUtc().toIso8601String(),
    );
    final future = _row(
      id: '00000000-0000-4000-8000-000000000022',
      code: 'FUTURE',
      startDate: now.add(const Duration(days: 1)).toUtc().toIso8601String(),
      endDate: now.add(const Duration(days: 10)).toUtc().toIso8601String(),
    );
    final inactive = _row(
      id: '00000000-0000-4000-8000-000000000023',
      code: 'INACTIVE',
      isActive: false,
    );
    final notRunning = _row(
      id: '00000000-0000-4000-8000-000000000024',
      code: 'NOTRUNNING',
      isRunning: false,
    );
    final exhausted = _row(
      id: '00000000-0000-4000-8000-000000000025',
      code: 'EXHAUSTED',
      remaining: 0,
    );

    for (final row in [expired, future, inactive, notRunning, exhausted]) {
      final repository = StoreOffersRepositoryImpl(_client((_) => row));
      await expectLater(
        GetStoreOfferUseCase(repository)(row['id']! as String, storeId: _store),
        throwsA(isA<FailureException>().having(
            (error) => error.failure.backendCode, 'code', 'offer_unavailable')),
      );
    }
  });

  test('treats missing remainingUsage as unlimited when other fields allow it',
      () async {
    final repository = StoreOffersRepositoryImpl(_client((_) {
      final row = _row(code: 'UNLIMITED');
      row.remove('remainingUsage');
      return row;
    }));
    final offer = await GetStoreOfferUseCase(repository)(_offer, storeId: _store);
    expect(offer.remainingUsage, isNull);
    expect(offer.code, 'UNLIMITED');
  });

  test('checkout sends selected offerCode and paymentMethod (no offerId)', () async {
    final payloads = <Object?>[];
    final remote = OrderRemoteDataSource(_client((request) {
      payloads.add(request.data);
      return {
        'id': 'test-receipt',
        'paymentMethod': 0,
        'offerId': _offer,
        'subTotal': 125,
        'discountAmount': 25,
        'deliveryFee': 0,
        'taxAmount': 5,
        'totalAmount': 105,
      };
    }));
    final receipt = await remote.checkout(
        orderType: 0, paymentMethod: 0, offerCode: _offerCode);
    await remote.checkout(orderType: 0, paymentMethod: 0);
    expect(payloads, [
      {'orderType': 0, 'paymentMethod': 0, 'offerCode': _offerCode},
      {'orderType': 0, 'paymentMethod': 0},
    ]);
    expect(
        payloads.any((payload) => (payload as Map).containsKey('offerId')),
        isFalse);
    expect(
        payloads
            .any((payload) => (payload as Map).containsKey('payWithInstaPay')),
        isFalse);
    expect(receipt.offerId, _offer);
    expect(receipt.discountAmount, 25);
    expect(receipt.taxAmount, 5);
    expect(receipt.totalAmount, 105);
  });

  test('checkout surfaces backend rejection for unavailable offer', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
    addTearDown(() => dio.close(force: true));
    final client = DioClient(_Storage(), dio: dio);
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      handler.reject(DioException(
        requestOptions: options,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: options,
          statusCode: 400,
          data: {
            'isSucceeded': false,
            'message': 'Offer is no longer available',
          },
        ),
      ));
    }));
    final remote = OrderRemoteDataSource(client);

    await expectLater(
      () => remote.checkout(
          orderType: 2,
          paymentMethod: 0,
          addressId: 'a1',
          offerCode: _offerCode),
      throwsA(isA<FailureException>().having(
          (e) => e.failure.debugMessage, 'message', 'Offer is no longer available')),
    );
  });
}
