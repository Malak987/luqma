import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/features/account/data/models/profile_envelope_model.dart';
import 'package:luqma_app/features/account/data/models/profile_model.dart';
import 'package:luqma_app/features/account/data/models/update_profile_request_model.dart';

/// The exact `data` object `GET /api/Account/GetProfile` returns, captured live
/// from the production API. See
/// `docs/ACCOUNT_PROFILE_BACKEND_CONTRACT.md`.
Map<String, dynamic> _profileJson() => <String, dynamic>{
      'id': '794d908f-8939-4c37-a568-4377294cf60b',
      'name': 'luqma_probe_120986',
      'email': 'someone@example.test',
      'phoneNumber': '+20349378080',
      'address': '1 Probe Street',
      'role': 'User',
      'emailConfirmed': true,
      'phoneNumberConfirmed': false,
      'isArchived': false,
      'createAt': '2026-11-28T15:56:05.416757Z',
      'updateAt': '0001-01-01T00:00:00',
    };

Map<String, dynamic> _envelope({Object? data, bool isSucceeded = true}) =>
    <String, dynamic>{
      'message': 'تم جلب الملف الشخصي بنجاح',
      'data': data ?? _profileJson(),
      'isSucceeded': isSucceeded,
      'timestamp': '2026-11-28T15:57:29.2481322Z',
    };

void main() {
  group('ProfileModel', () {
    test('parses every field the API returns', () {
      final profile = ProfileModel.fromEnvelope(data: _profileJson());

      expect(profile.id, '794d908f-8939-4c37-a568-4377294cf60b');
      expect(profile.name, 'luqma_probe_120986');
      expect(profile.email, 'someone@example.test');
      expect(profile.phoneNumber, '+20349378080');
      expect(profile.address, '1 Probe Street');
      expect(profile.role, 'User');
      expect(profile.emailConfirmed, isTrue);
      expect(profile.phoneNumberConfirmed, isFalse);
      expect(profile.isArchived, isFalse);
      expect(profile.createdAt, DateTime.utc(2026, 11, 28, 15, 56, 5, 0, 416757));
    });

    test('maps the never-updated sentinel updateAt to null', () {
      final profile = ProfileModel.fromEnvelope(data: _profileJson());

      expect(profile.updatedAt, isNull,
          reason: '"0001-01-01T00:00:00" means the profile was never updated, '
              'and a year-1 date must never be shown to the user');
    });

    test('parses a real updateAt timestamp', () {
      final json = _profileJson()
        ..['updateAt'] = '2026-11-28T15:57:40.478277Z';

      final profile = ProfileModel.fromEnvelope(data: json);

      expect(profile.updatedAt, DateTime.utc(2026, 11, 28, 15, 57, 40, 0, 478277));
    });

    test('tolerates a cleared (empty) editable field', () {
      // The API accepts a request that omits a field and stores "" for it.
      final json = _profileJson()
        ..['name'] = ''
        ..['phoneNumber'] = ''
        ..['address'] = '';

      final domain = ProfileModel.fromEnvelope(data: json).toDomain();

      expect(domain.name, isEmpty);
      expect(domain.hasName, isFalse);
      expect(domain.hasPhoneNumber, isFalse);
      expect(domain.hasAddress, isFalse);
      expect(domain.hasEmail, isTrue,
          reason: 'the email is still present even when the rest is cleared');
    });

    test('defaults an absent optional string to empty and flag to false', () {
      final json = _profileJson()
        ..remove('role')
        ..remove('emailConfirmed')
        ..remove('phoneNumberConfirmed')
        ..remove('isArchived')
        ..remove('createAt')
        ..remove('updateAt');

      final profile = ProfileModel.fromEnvelope(data: json);

      expect(profile.role, isEmpty);
      expect(profile.emailConfirmed, isFalse);
      expect(profile.phoneNumberConfirmed, isFalse);
      expect(profile.isArchived, isFalse);
      expect(profile.createdAt, isNull);
      expect(profile.updatedAt, isNull);
    });

    test('rejects a non-boolean emailConfirmed instead of guessing', () {
      final json = _profileJson()..['emailConfirmed'] = 'true';

      expect(
        () => ProfileModel.fromEnvelope(data: json),
        throwsA(isA<FormatException>()),
        reason: 'a wrong type on a security-relevant flag must fail loudly',
      );
    });

    test('rejects a non-boolean phoneNumberConfirmed instead of guessing', () {
      final json = _profileJson()..['phoneNumberConfirmed'] = 'false';

      expect(
        () => ProfileModel.fromEnvelope(data: json),
        throwsA(isA<FormatException>()),
        reason: 'a wrong type on a security-relevant flag must fail loudly',
      );
    });

    test('rejects a non-string field', () {
      final json = _profileJson()..['phoneNumber'] = 20349378080;

      expect(
        () => ProfileModel.fromEnvelope(data: json),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects a payload with no id', () {
      final json = _profileJson()..remove('id');

      expect(
        () => ProfileModel.fromEnvelope(data: json),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects a payload that is not an object', () {
      expect(
        () => ProfileModel.fromEnvelope(data: 'not an object'),
        throwsA(isA<FormatException>()),
      );
    });

    test('exposes the email only when the backend supplied one', () {
      final withEmail = ProfileModel.fromEnvelope(data: _profileJson());
      expect(withEmail.toDomain().verifiedEmail, 'someone@example.test');

      final blank = ProfileModel.fromEnvelope(
        data: _profileJson()..['email'] = '   ',
      ).toDomain();
      expect(blank.verifiedEmail, isNull);
      expect(blank.hasEmail, isFalse);
    });

    test('maps to the domain entity unchanged', () {
      final domain = ProfileModel.fromEnvelope(data: _profileJson()).toDomain();

      expect(domain.id, '794d908f-8939-4c37-a568-4377294cf60b');
      expect(domain.name, 'luqma_probe_120986');
      expect(domain.email, 'someone@example.test');
      expect(domain.emailConfirmed, isTrue);
      expect(domain.phoneNumberConfirmed, isFalse);
      expect(domain.isArchived, isFalse);
    });
  });

  group('ProfileEnvelopeModel', () {
    test('parses the GetProfile success envelope', () {
      final envelope = ProfileEnvelopeModel.fromJson(_envelope());

      expect(envelope.isSucceeded, isTrue);
      expect(envelope.message, 'تم جلب الملف الشخصي بنجاح');
      expect(envelope.data, isNotNull);
      expect(envelope.data!.email, 'someone@example.test');
    });

    test('parses the UpdateProfile success envelope whose data is ""', () {
      final envelope = ProfileEnvelopeModel.fromJson(
        _envelope(data: ''),
      );

      expect(envelope.isSucceeded, isTrue);
      expect(envelope.rawData, '');
      expect(envelope.data, isNull,
          reason: 'an empty payload carries no profile record, and the caller '
              'must not invent one');
    });

    test('treats isSucceeded false as a failure and keeps the message', () {
      final envelope = ProfileEnvelopeModel.fromJson(
        _envelope(data: null, isSucceeded: false),
      );

      expect(envelope.isSucceeded, isFalse);
      expect(envelope.data, isNull);
    });

    test('rejects an envelope with no boolean isSucceeded', () {
      expect(
        () => ProfileEnvelopeModel.fromJson(
          <String, dynamic>{'data': _profileJson()},
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test('accepts a loosely typed map, as Dio delivers', () {
      final loose = <Object?, Object?>{
        'message': 'ok',
        'data': _profileJson(),
        'isSucceeded': true,
      };

      final envelope = ProfileEnvelopeModel.fromJson(loose);

      expect(envelope.isSucceeded, isTrue);
      expect(envelope.data!.name, 'luqma_probe_120986');
    });
  });

  group('UpdateProfileRequestModel', () {
    test('serialises exactly the four documented keys', () {
      final json = const UpdateProfileRequestModel(
        userName: 'name',
        email: 'someone@example.test',
        phoneNumber: '+20349378080',
        address: '1 Probe Street',
      ).toJson();

      expect(json, <String, dynamic>{
        'userName': 'name',
        'email': 'someone@example.test',
        'phoneNumber': '+20349378080',
        'address': '1 Probe Street',
      });
      expect(json.keys, hasLength(4),
          reason: 'no server-managed field can be expressed, so none is sent');
    });

    test('never carries a server-managed field', () {
      final json = const UpdateProfileRequestModel(
        userName: 'name',
        email: 'someone@example.test',
        phoneNumber: '',
        address: '',
      ).toJson();

      for (final forbidden in <String>[
        'id',
        'role',
        'emailConfirmed',
        'phoneNumberConfirmed',
        'isArchived',
        'createAt',
        'updateAt',
      ]) {
        expect(json.containsKey(forbidden), isFalse);
      }
    });
  });
}
