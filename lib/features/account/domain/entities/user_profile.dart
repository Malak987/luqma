import 'package:equatable/equatable.dart';

/// The signed-in user's account record, exactly as
/// `GET /api/Account/GetProfile` returns it.
///
/// `id`, `role`, `isArchived`, `createdAt` and `updatedAt` are read-only here:
/// `UpdateProfile` accepts none of them, so the profile screen never edits
/// them (see `docs/ACCOUNT_PROFILE_BACKEND_CONTRACT.md`).
class UserProfile extends Equatable {
  const UserProfile({
    required this.id,
    required this.name,
    required this.email,
    required this.phoneNumber,
    required this.address,
    required this.role,
    required this.emailConfirmed,
    required this.phoneNumberConfirmed,
    required this.isArchived,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String email;
  final String phoneNumber;
  final String address;
  final String role;

  /// The backend's own email-confirmation flag. It is only ever *read*: the
  /// app never sets it, and `UpdateProfile` does not change it.
  final bool emailConfirmed;

  /// The backend's own phone-number confirmation flag. Read-only; no phone OTP
  /// flow exists in the app.
  final bool phoneNumberConfirmed;
  final bool isArchived;

  /// `null` while the account has never been updated — the API answers
  /// `"0001-01-01T00:00:00"` until the first successful update.
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// The account email, or `null` when the backend did not supply one.
  ///
  /// This is the single source of the address used by the in-app password
  /// reset. Callers must treat `null` as "unknown" and never substitute a
  /// cached or previously typed address.
  String? get verifiedEmail {
    final trimmed = email.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  bool get hasEmail => verifiedEmail != null;
  bool get hasName => name.trim().isNotEmpty;
  bool get hasPhoneNumber => phoneNumber.trim().isNotEmpty;
  bool get hasAddress => address.trim().isNotEmpty;

  @override
  List<Object?> get props => <Object?>[
        id,
        name,
        email,
        phoneNumber,
        address,
        role,
        emailConfirmed,
        phoneNumberConfirmed,
        isArchived,
        createdAt,
        updatedAt,
      ];
}
