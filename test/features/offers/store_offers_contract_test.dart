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
const _store = '00000000-0000-4000-8000-000000000002';
const _otherStore = '00000000-0000-4000-8000-000000000003';

class _Storage extends SecureStorageService {
  _Storage() : super(const FlutterSecureStorage());

  @override
  Future<String?> getToken() async => 'fake-auth-token';
}

Map<String, Object?> _row({String store = _store, int remaining = 5}) => {
      'id': _offer,
      'storeId': store,
      'storeNameAr': 'مطعم تجريبي',
      'storeNameEn': 'Test restaurant',
      'titleAr': 'عرض تجريبي',
      'titleEn': 'Test offer',
      'startDate': '2020-01-01T00:00:00Z',
      'endDate': '2099-01-01T00:00:00Z',
      'discountPercentage': 20,
      'isFreeDelivery': true,
      'remainingUsage': remaining,
      'isActive': true,
      'isRunning': true,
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
  test('offers use authenticated filters and read every advertised page', () async {
    final calls = <RequestOptions>[];
    final scopedRepository = StoreOffersRepositoryImpl(_client((request) {
      calls.add(request);
      final page = request.queryParameters['pageNumber'] as int;
      return {
        'items': page == 1 ? [_row()] : [_row(store: _otherStore)..['id'] = _otherStore, {}],
        'pageNumber': page,
        'totalPages': 2,
        'hasNextPage': page == 1,
      };
    }));
    final result = await GetStoreOffersUseCase(scopedRepository)(storeId: _store);
    expect(result.single.discountPercentage, 20);
    expect(result.single.isFreeDelivery, isTrue);
    expect(result.single.estimatedDiscount(125), 25);
    expect(calls.map((call) => call.path), [ApiConstants.storeOffers, ApiConstants.storeOffers]);
    expect(calls.first.headers['Authorization'], 'Bearer fake-auth-token');
    expect(calls.first.queryParameters, {
      'pageNumber': 1, 'pageSize': 20, 'isActive': true, 'isRunning': true, 'storeId': _store,
    });
  });

  test('offer detail rejects an offer with no remaining uses or a different store', () async {
    for (final row in [_row(remaining: 0), _row(store: _otherStore)]) {
      RequestOptions? call;
      final repository = StoreOffersRepositoryImpl(_client((request) {
        call = request;
        return row;
      }));
      await expectLater(
        GetStoreOfferUseCase(repository)(_offer, storeId: _store),
        throwsA(isA<FailureException>()
            .having((error) => error.failure.backendCode, 'code', 'offer_unavailable')),
      );
      expect(call?.path, ApiConstants.storeOfferById(_offer));
    }
  });

  test('checkout sends only the selected offer and reads the confirmed amounts', () async {
    final payloads = <Object?>[];
    final remote = OrderRemoteDataSource(_client((request) {
      payloads.add(request.data);
      return {
        'id': 'test-receipt',
        'offerId': _offer,
        'subTotal': 125,
        'discountAmount': 25,
        'deliveryFee': 0,
        'taxAmount': 5,
        'totalAmount': 105,
      };
    }));
    final receipt = await remote.checkout(orderType: 0, offerId: _offer);
    await remote.checkout(orderType: 0);
    expect(payloads, [
      {'orderType': 0, 'offerId': _offer},
      {'orderType': 0},
    ]);
    expect(receipt.offerId, _offer);
    expect(receipt.discountAmount, 25);
    expect(receipt.taxAmount, 5);
    expect(receipt.totalAmount, 105);
  });
}
