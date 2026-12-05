import '../entities/home_ad_banner.dart';

abstract interface class HomeAdsRepository {
  Future<List<HomeAdBanner>> getActiveAds();
  Future<String?> getAdvertisedItemId(HomeAdBanner ad);
}
