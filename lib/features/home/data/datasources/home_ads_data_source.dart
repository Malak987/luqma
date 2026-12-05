import '../../../../core/network/dio_client.dart';
import '../../domain/entities/home_ad_banner.dart';

/// Transport-level source of promotional banners.
abstract interface class HomeAdsDataSource {
  Future<List<HomeAdBanner>> fetchActiveAds();
}

/// The delivered implementation while no ads endpoint exists.
///
/// It performs no request: calling a path the backend does not serve would be
/// an invented endpoint. Returning an empty list makes Home fall back to the
/// default banner, which is the documented behaviour.
final class NoAdsDataSource implements HomeAdsDataSource {
  const NoAdsDataSource();

  @override
  Future<List<HomeAdBanner>> fetchActiveAds() async =>
      const <HomeAdBanner>[];
}

/// Reads the advertisement collection using the shared API client.
final class AdvertisementDataSource implements HomeAdsDataSource {
  const AdvertisementDataSource(this._client);
  final DioClient _client;

  @override
  Future<List<HomeAdBanner>> fetchActiveAds() async {
    final response = await _client.dio.get<Object?>(
      '/api/Advertisement/GetAll',
      queryParameters: const {'pageNumber': 1, 'pageSize': 20},
    );
    final body = response.data;
    if (body is! Map || body['isSucceeded'] == false) {
      throw const FormatException('Invalid advertisement response');
    }
    final data = body['data'];
    final items = data is Map ? data['items'] : data;
    if (items is! List) {
      throw const FormatException('Invalid advertisement collection');
    }
    return [for (final row in items)
      if (_readBanner(row) case final banner?) banner,
    ];
  }

  Future<String?> fetchAdvertisedItemId(HomeAdBanner ad) async {
    final response = await _client.dio.get<Object?>(
      '/api/Advertisement/GetById/${Uri.encodeComponent(ad.id)}',
    );
    final body = response.data;
    if (body is! Map || body['isSucceeded'] == false) return null;
    final data = body['data'];
    if (data is! Map || data['isActive'] == false) return null;
    final storeId = data['storeId'];
    if (storeId is String && storeId.toLowerCase() != ad.storeId?.toLowerCase()) return null;
    final itemId = data['menuItemId'];
    return itemId is String ? itemId : null;
  }

  HomeAdBanner? _readBanner(Object? value) {
    if (value is! Map || value['isActive'] == false) return null;
    final id = value['id'];
    final storeId = value['storeId'];
    final image = value['imageUrl'];
    if (id is! String || storeId is! String || image is! String ||
        id.trim().isEmpty || storeId.trim().isEmpty || image.trim().isEmpty) return null;
    final itemId = value['menuItemId'];
    return HomeAdBanner(id: id, imageUrl: image.trim(), storeId: storeId,
      menuItemId: itemId is String ? itemId : null);
  }
}
