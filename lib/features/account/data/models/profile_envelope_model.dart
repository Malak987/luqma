import 'profile_model.dart';

/// The uniform Luqma envelope: `{message, data, isSucceeded, timestamp}`.
///
/// Used by both profile endpoints. `GetProfile` returns a `data` object,
/// `UpdateProfile` returns `data: ""`, so the payload is kept raw and only
/// interpreted by the caller that knows which endpoint answered.
final class ProfileEnvelopeModel {
  const ProfileEnvelopeModel({
    required this.isSucceeded,
    this.message,
    this.data,
    this.rawData,
  });

  final bool isSucceeded;
  final String? message;

  /// Present only when `isSucceeded` is true and `data` was a usable object.
  final ProfileModel? data;

  /// The untouched `data` value, for diagnostics and contract-drift tests.
  final Object? rawData;

  factory ProfileEnvelopeModel.fromJson(
    Object? json, {
    String description = 'Profile response envelope',
    bool requireProfile = false,
  }) {
    final envelope = _asStringKeyedMap(json, description);
    final isSucceeded = envelope['isSucceeded'];

    if (isSucceeded is! bool) {
      throw FormatException('Invalid $description');
    }

    final message = _nonEmptyString(envelope['message']);
    final rawData = envelope['data'];

    if (!isSucceeded) {
      return ProfileEnvelopeModel(
        isSucceeded: false,
        message: message,
        rawData: rawData,
      );
    }

    final data = _profileOrNull(rawData, description);
    if (requireProfile && data == null) {
      // `GetProfile` must return a record. `UpdateProfile` legitimately
      // answers with `data: ""`, which is why the strictness is opt-in.
      throw FormatException('Invalid $description');
    }

    return ProfileEnvelopeModel(
      isSucceeded: true,
      message: message,
      rawData: rawData,
      data: data,
    );
  }
}

ProfileModel? _profileOrNull(Object? data, String description) {
  if (data is Map<Object?, Object?> || data is Map<String, dynamic>) {
    return ProfileModel.fromEnvelope(data: data, description: description);
  }
  return null;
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

String? _nonEmptyString(Object? value) {
  if (value is! String) {
    return null;
  }
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}
