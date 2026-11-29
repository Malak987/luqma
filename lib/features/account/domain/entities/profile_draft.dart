import 'package:equatable/equatable.dart';

import 'user_profile.dart';

/// The four editable fields of `PUT /api/Account/UpdateProfile`.
///
/// The endpoint accepts `userName`, `email`, `phoneNumber` and `address`, and
/// **clears** any of them that is omitted or empty (verified live — see
/// `docs/ACCOUNT_PROFILE_BACKEND_CONTRACT.md`). A draft therefore always
/// carries a value for all four: unchanged fields keep the value currently
/// stored on the server instead of being sent blank.
class ProfileDraft extends Equatable {
  const ProfileDraft({
    required this.userName,
    required this.email,
    required this.phoneNumber,
    required this.address,
  });

  /// Builds a draft from a loaded profile, so an edit form starts from the
  /// authoritative values rather than from whatever the UI happens to hold.
  factory ProfileDraft.fromProfile(UserProfile profile) {
    return ProfileDraft(
      userName: profile.name,
      email: profile.email,
      phoneNumber: profile.phoneNumber,
      address: profile.address,
    );
  }

  final String userName;
  final String email;
  final String phoneNumber;
  final String address;

  @override
  List<Object?> get props => <Object?>[userName, email, phoneNumber, address];
}
