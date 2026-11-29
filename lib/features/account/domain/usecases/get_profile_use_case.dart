import '../entities/user_profile.dart';
import '../repositories/profile_repository.dart';

/// Reads the authenticated user's profile.
///
/// Knows nothing about Dio, Flutter widgets, GetIt or storage.
class GetProfileUseCase {
  const GetProfileUseCase(this._repository);

  final ProfileRepository _repository;

  Future<UserProfile> call() => _repository.getProfile();
}
