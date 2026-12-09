import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/error/failures.dart';
import 'package:luqma_app/features/account/data/datasources/profile_remote_data_source.dart';
import 'package:luqma_app/features/account/data/models/profile_model.dart';
import 'package:luqma_app/features/account/data/models/update_profile_request_model.dart';
import 'package:luqma_app/features/account/data/repositories/profile_repository_impl.dart';
import 'package:luqma_app/features/account/domain/entities/profile_draft.dart';

ProfileModel _model() => ProfileModel.fromEnvelope(data: <String, dynamic>{
      'id': '794d908f-8939-4c37-a568-4377294cf60b',
      'name': 'name',
      'email': 'someone@example.test',
      'phoneNumber': '+20349378080',
      'address': '1 Probe Street',
      'role': 'User',
      'emailConfirmed': true,
      'phoneNumberConfirmed': false,
      'isArchived': false,
      'createAt': '2026-11-28T15:56:05.416757Z',
      'updateAt': '0001-01-01T00:00:00',
    });

void main() {
  group('ProfileRepositoryImpl.getProfile', () {
    test('maps the model to the domain entity', () async {
      final repository =
          ProfileRepositoryImpl(_FakeDataSource(model: _model()));

      final profile = await repository.getProfile();

      expect(profile.email, 'someone@example.test');
      expect(profile.emailConfirmed, isTrue);
      expect(profile.verifiedEmail, 'someone@example.test');
    });

    test('converts a RemoteException into a FailureException', () async {
      final repository = ProfileRepositoryImpl(
        _FakeDataSource(
          getError: const RemoteException(
            code: FailureCode.validation,
            message: 'المستخدم غير موجود',
          ),
        ),
      );

      await expectLater(
        repository.getProfile(),
        throwsA(
          isA<FailureException>()
              .having((error) => error.failure.code, 'code',
                  FailureCode.validation)
              .having(
                (error) => error.failure.debugMessage,
                'debugMessage',
                'المستخدم غير موجود',
              ),
        ),
      );
    });

    test('converts an unexpected error into an unknown failure', () async {
      final repository = ProfileRepositoryImpl(
        _FakeDataSource(getError: StateError('boom with a secret')),
      );

      await expectLater(
        repository.getProfile(),
        throwsA(
          isA<FailureException>()
              .having(
                (error) => error.failure.code,
                'code',
                FailureCode.unknown,
              )
              .having(
                (error) => error.failure.debugMessage,
                'debugMessage',
                isNot(contains('secret')),
              ),
        ),
      );
    });
  });

  group('ProfileRepositoryImpl.updateProfile', () {
    test('trims the editable fields before sending them', () async {
      final dataSource = _FakeDataSource();
      final repository = ProfileRepositoryImpl(dataSource);

      await repository.updateProfile(
        draft: const ProfileDraft(
          userName: '  name  ',
          email: '  someone@example.test  ',
          phoneNumber: ' +20349378080 ',
          address: '  1 Probe Street  ',
        ),
      );

      final request = dataSource.lastRequest!;
      expect(request.userName, 'name');
      expect(request.email, 'someone@example.test');
      expect(request.phoneNumber, '+20349378080');
      expect(request.address, '1 Probe Street');
      expect(
        request.toJson(),
        <String, dynamic>{
          'userName': 'name',
          'email': 'someone@example.test',
          'phoneNumber': '+20349378080',
          'address': '1 Probe Street',
        },
      );
    });

    test('always sends all four fields, unchanged ones included', () async {
      final dataSource = _FakeDataSource();
      final repository = ProfileRepositoryImpl(dataSource);

      // The API clears a field it is not given, so a draft built from the
      // loaded profile must be forwarded whole.
      await repository.updateProfile(
        draft: const ProfileDraft(
          userName: 'name',
          email: 'someone@example.test',
          phoneNumber: '',
          address: '',
        ),
      );

      expect(dataSource.lastRequest!.userName, 'name');
      expect(dataSource.lastRequest!.email, 'someone@example.test');
      expect(dataSource.lastRequest!.phoneNumber, '');
      expect(dataSource.lastRequest!.address, '');
    });

    test('returns nothing, so the caller must re-read the profile', () async {
      final repository = ProfileRepositoryImpl(_FakeDataSource());

      await expectLater(
        repository.updateProfile(
          draft: const ProfileDraft(
            userName: 'name',
            email: 'someone@example.test',
            phoneNumber: '',
            address: '',
          ),
        ),
        completes,
      );
    });

    test('converts a RemoteException into a FailureException', () async {
      final repository = ProfileRepositoryImpl(
        _FakeDataSource(
          updateError: const RemoteException(
            code: FailureCode.validation,
            message: 'تعذر تحديث الملف الشخصي',
          ),
        ),
      );

      await expectLater(
        repository.updateProfile(
          draft: const ProfileDraft(
            userName: 'name',
            email: 'someone@example.test',
            phoneNumber: '',
            address: '',
          ),
        ),
        throwsA(
          isA<FailureException>().having(
            (error) => error.failure.debugMessage,
            'debugMessage',
            'تعذر تحديث الملف الشخصي',
          ),
        ),
      );
    });
  });
}

class _FakeDataSource implements ProfileRemoteDataSource {
  _FakeDataSource({this.model, this.getError, this.updateError});

  final ProfileModel? model;
  final Object? getError;
  final Object? updateError;

  UpdateProfileRequestModel? lastRequest;

  @override
  Future<ProfileModel> getProfile() async {
    final error = getError;
    if (error != null) {
      throw error;
    }
    return model!;
  }

  @override
  Future<void> updateProfile(UpdateProfileRequestModel request) async {
    lastRequest = request;
    final error = updateError;
    if (error != null) {
      throw error;
    }
  }
}
