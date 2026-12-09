import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/error/failures.dart';
import 'package:luqma_app/features/account/domain/entities/profile_draft.dart';
import 'package:luqma_app/features/account/domain/entities/user_profile.dart';
import 'package:luqma_app/features/account/domain/repositories/profile_repository.dart';
import 'package:luqma_app/features/account/domain/usecases/get_profile_use_case.dart';
import 'package:luqma_app/features/account/domain/usecases/update_profile_use_case.dart';

UserProfile _profile() => const UserProfile(
      id: 'id',
      name: 'name',
      email: 'someone@example.test',
      phoneNumber: '+20349378080',
      address: '1 Probe Street',
      role: 'User',
      emailConfirmed: true,
      phoneNumberConfirmed: false,
      isArchived: false,
    );

void main() {
  group('GetProfileUseCase', () {
    test('returns the profile the repository reports', () async {
      final useCase = GetProfileUseCase(_FakeRepository(profile: _profile()));

      final profile = await useCase();

      expect(profile.email, 'someone@example.test');
    });

    test('propagates a failure', () async {
      final useCase = GetProfileUseCase(
        _FakeRepository(
          getError: const FailureException(Failure(FailureCode.network)),
        ),
      );

      await expectLater(useCase(), throwsA(isA<FailureException>()));
    });
  });

  group('UpdateProfileUseCase', () {
    test('forwards the draft untouched', () async {
      final repository = _FakeRepository(profile: _profile());
      final useCase = UpdateProfileUseCase(repository);
      const draft = ProfileDraft(
        userName: 'name',
        email: 'someone@example.test',
        phoneNumber: '',
        address: '',
      );

      await useCase(draft: draft);

      expect(repository.lastDraft, draft);
    });

    test('returns void, so no updated profile is invented', () async {
      final useCase = UpdateProfileUseCase(_FakeRepository(profile: _profile()));

      await expectLater(
        useCase(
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
  });

  group('ProfileDraft.fromProfile', () {
    test('carries every stored value so nothing is cleared', () {
      final draft = ProfileDraft.fromProfile(_profile());

      expect(draft.userName, 'name');
      expect(draft.email, 'someone@example.test');
      expect(draft.phoneNumber, '+20349378080');
      expect(draft.address, '1 Probe Street');
    });
  });
}

class _FakeRepository implements ProfileRepository {
  _FakeRepository({this.profile, this.getError});

  final UserProfile? profile;
  final Object? getError;

  ProfileDraft? lastDraft;

  @override
  Future<UserProfile> getProfile() async {
    final error = getError;
    if (error != null) {
      throw error;
    }
    return profile!;
  }

  @override
  Future<void> updateProfile({required ProfileDraft draft}) async {
    lastDraft = draft;
  }
}
