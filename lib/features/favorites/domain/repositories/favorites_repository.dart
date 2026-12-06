import '../entities/favorite_menu_item.dart';
import '../entities/favorites_cache_snapshot.dart';
import '../entities/favorites_page.dart';

abstract interface class FavoritesRepository {
  Future<FavoritesCacheSnapshot?> readCache(String userId);
  Future<void> writeCache(String userId, FavoritesCacheSnapshot snapshot);
  Future<FavoriteMenuItem> addToFavorites(
    String menuItemId, {
    String? expectedUserId,
  });
  Future<String> removeFromFavorites(
    String menuItemId, {
    String? expectedUserId,
  });
  Future<FavoritesPage> getMyFavorites({
    required int pageNumber,
    required int pageSize,
    String? expectedUserId,
  });
  Future<bool> isFavorite(
    String menuItemId, {
    String? expectedUserId,
  });
  Future<int> getCount();
}
