import '../../domain/entities/user_profile.dart';

/// Wire model for the `data` object of `GET /api/Account/GetProfile`.
///
/// The shape was verified live against the production API:
///
/// ```json
/// {"id": "...", "name": "...", "email": "...", "phoneNumber": "...",
///  "address": "...", "role": "User", "emailConfirmed": true,
///  "phoneNumberConfirmed": false,
///  "isArchived": false, "createAt": "...", "updateAt": "0001-01-01T00:00:00"}
/// ```
///
/// Every field is a JSON string except `emailConfirmed`, `phoneNumberConfirmed`
/// and `isArchived`, which are booleans. See
/// `docs/ACCOUNT_PROFILE_BACKEND_CONTRACT.md` for the full record.
final class ProfileModel {
  const ProfileModel({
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
  final bool emailConfirmed;
  final bool phoneNumberConfirmed;
  final bool isArchived;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Builds a model from the envelope's `data`.
  ///
  /// Throws a [FormatException] when the payload is not a string-keyed object,
  /// or when a present confirmation flag / `isArchived` is not a boolean:
  /// silently guessing a security-relevant flag would be worse than failing.
  /// Missing *strings* default to `""` and missing *booleans* to `false`,
  /// because a missing confirmation flag must never be shown as verified.
  factory ProfileModel.fromEnvelope({
    required Object? data,
    String description = 'Profile response',
  }) {
    final map = _asStringKeyedMap(data, description);

    final id = _string(map, 'id');
    if (id.isEmpty) {
      throw FormatException('$description carries no id');
    }

    return ProfileModel(
      id: id,
      name: _string(map, 'name'),
      email: _string(map, 'email'),
      phoneNumber: _string(map, 'phoneNumber'),
      address: _string(map, 'address'),
      role: _string(map, 'role'),
      emailConfirmed: _flag(map, 'emailConfirmed'),
      phoneNumberConfirmed: _flag(map, 'phoneNumberConfirmed'),
      isArchived: _flag(map, 'isArchived'),
      createdAt: _timestamp(map, 'createAt'),
      updatedAt: _timestamp(map, 'updateAt'),
    );
  }

  UserProfile toDomain() {
    return UserProfile(
      id: id,
      name: name,
      email: email,
      phoneNumber: phoneNumber,
      address: address,
      role: role,
      emailConfirmed: emailConfirmed,
      phoneNumberConfirmed: phoneNumberConfirmed,
      isArchived: isArchived,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }
}

Map<String, dynamic> _asStringKeyedMap(Object? value, String description) {
  if (value is Map<String, dynamic>) {
    return value;
  }

  if (value is Map<Object?, Object?>) {
    final result = <String, dynamic>{};
    for (final entry in value.entries) {
      final key = entry.key;
      if (key is! String) {
        throw FormatException('Invalid $description');
      }
      result[key] = entry.value;
    }
    return result;
  }

  throw FormatException('Invalid $description');
}

String _string(Map<String, dynamic> map, String key) {
  final value = map[key];
  if (value == null) {
    return '';
  }
  if (value is! String) {
    throw FormatException('Profile field "$key" must be a string');
  }
  return value;
}

bool _flag(Map<String, dynamic> map, String key) {
  final value = map[key];
  if (value == null) {
    return false;
  }
  if (value is! bool) {
    throw FormatException('Profile field "$key" must be a boolean');
  }
  return value;
}

/// Parses an ISO-8601 timestamp.
///
/// The API emits `"0001-01-01T00:00:00"` for `updateAt` until the first
/// successful update; that sentinel means "never", so it maps to `null`
/// instead of surfacing a year-1 date to the user.
DateTime? _timestamp(Map<String, dynamic> map, String key) {
  final value = map[key];
  if (value is! String || value.trim().isEmpty) {
    return null;
  }
  final parsed = DateTime.tryParse(value.trim());
  if (parsed == null || parsed.year <= 1) {
    return null;
  }
  return parsed.toUtc();
}
