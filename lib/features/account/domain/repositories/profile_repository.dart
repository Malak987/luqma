import '../entities/profile_draft.dart';
import '../entities/user_profile.dart';

abstract interface class ProfileRepository {
  /// Reads the signed-in user's profile.
  ///
  /// The endpoint is authenticated, so this always reflects the account that
  /// owns the stored token — never a cached address from another session.
  Future<UserProfile> getProfile();

  /// Replaces the editable profile fields.
  ///
  /// Returns `void` on purpose: the API answers with `data: ""` and no profile
  /// record, and it is verified to ignore a changed `email` while still
  /// reporting success. The caller must therefore re-read the profile to learn
  /// what was actually stored, instead of trusting the submitted draft.
  Future<void> updateProfile({required ProfileDraft draft});
}
