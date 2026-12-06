import '../../../../core/error/failures.dart';
import '../queries/favorite_identifiers.dart';
import '../repositories/favorites_repository.dart';

class RemoveFromFavoritesUseCase {
  const RemoveFromFavoritesUseCase(this._repository);
  final FavoritesRepository _repository;

  Future<String> call(String menuItemId, {String? expectedUserId}) {
    final id = menuItemId.trim();
    if (!isFavoriteMenuItemId(id)) {
      throw const FailureException(
        Failure(FailureCode.validation, debugMessage: 'Invalid favorite item'),
      );
    }
    return _repository.removeFromFavorites(id, expectedUserId: expectedUserId);
  }
}
