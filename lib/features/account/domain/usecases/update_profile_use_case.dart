import '../entities/profile_draft.dart';
import '../repositories/profile_repository.dart';

/// Replaces the editable profile fields.
///
/// Returns nothing: the backend reports success without echoing the stored
/// record and silently ignores a changed `email`, so the only trustworthy
/// follow-up is a fresh `GetProfile` (see [GetProfileUseCase]).
///
/// Knows nothing about Dio, Flutter widgets, GetIt or storage.
class UpdateProfileUseCase {
  const UpdateProfileUseCase(this._repository);

  final ProfileRepository _repository;

  Future<void> call({required ProfileDraft draft}) {
    return _repository.updateProfile(draft: draft);
  }
}
