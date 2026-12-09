import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/error/failures.dart';
import 'package:luqma_app/features/account/domain/entities/profile_draft.dart';
import 'package:luqma_app/features/account/domain/entities/user_profile.dart';
import 'package:luqma_app/features/account/domain/repositories/profile_repository.dart';
import 'package:luqma_app/features/account/domain/usecases/get_profile_use_case.dart';
import 'package:luqma_app/features/account/domain/usecases/update_profile_use_case.dart';
import 'package:luqma_app/features/account/presentation/cubit/profile_cubit.dart';
import 'package:luqma_app/features/account/presentation/cubit/profile_state.dart';

const _email = 'someone@example.test';

UserProfile _profile({
  String email = _email,
  bool emailConfirmed = true,
  bool phoneNumberConfirmed = false,
}) =>
    UserProfile(
      id: 'id',
      name: 'name',
      email: email,
      phoneNumber: '+20349378080',
      address: '1 Probe Street',
      role: 'User',
      emailConfirmed: emailConfirmed,
      phoneNumberConfirmed: phoneNumberConfirmed,
      isArchived: false,
    );

void main() {
  group('ProfileCubit.load', () {
    test('emits loading then ready with the profile', () async {
      final cubit = _cubit(_FakeRepository(profile: _profile()));

      final emissions = await _emissionsDuring(cubit, cubit.load);

      expect(emissions, hasLength(2));
      expect(emissions[0].status, ProfileStatus.loading);
      expect(emissions[0].isLoading, isTrue);
      expect(emissions[1].status, ProfileStatus.ready);
      expect(emissions[1].profile?.email, _email);
      expect(emissions[1].isReady, isTrue);
      expect(emissions[1].email, _email);
    });

    test('emits failure and keeps the backend message', () async {
      final cubit = _cubit(
        _FakeRepository(
          getError: const FailureException(
            Failure(FailureCode.network, debugMessage: 'Network request failed'),
          ),
        ),
      );

      await cubit.load();

      expect(cubit.state.status, ProfileStatus.failure);
      expect(cubit.state.hasLoadFailure, isTrue);
      expect(cubit.state.failure?.code, FailureCode.network);
      expect(cubit.state.profile, isNull);
      expect(cubit.state.email, isNull);
    });

    test('collapses concurrent loads into one request', () async {
      final repository = _FakeRepository(profile: _profile());
      final cubit = _cubit(repository);

      final first = cubit.load();
      final second = cubit.load();
      await first;
      await second;

      expect(repository.getCalls, 1);
    });

    test('converts an unexpected error into an unknown failure', () async {
      final cubit = _cubit(_FakeRepository(getError: StateError('boom secret')));

      await cubit.load();

      expect(cubit.state.failure?.code, FailureCode.unknown);
      expect(cubit.state.failure?.debugMessage, isNot(contains('secret')));
    });
  });

  group('ProfileCubit.update', () {
    test('re-reads the profile and exposes it as ready', () async {
      final repository = _FakeRepository(profile: _profile());
      final cubit = _cubit(repository);
      await cubit.load();

      final emissions = await _emissionsDuring(
        cubit,
        () => cubit.update(
          const ProfileDraft(
            userName: 'new name',
            email: _email,
            phoneNumber: '+201111111111',
            address: '2 New Street',
          ),
        ),
      );

      expect(emissions.first.isSaving, isTrue);
      expect(repository.lastDraft?.userName, 'new name');
      expect(repository.lastDraft?.phoneNumber, '+201111111111');
      expect(repository.getCalls, 2,
          reason: 'one load plus the mandatory re-read after the save');
      expect(cubit.state.isSaving, isFalse);
      expect(cubit.state.isReady, isTrue);
      expect(cubit.state.hasSaveFailure, isFalse);
      expect(cubit.state.emailChangeIgnored, isFalse);
    });

    test('preserves unchanged fields in the draft it forwards', () async {
      final repository = _FakeRepository(profile: _profile());
      final cubit = _cubit(repository);
      await cubit.load();

      // A draft built from the loaded profile keeps every stored value.
      await cubit.update(ProfileDraft.fromProfile(_profile()));

      expect(repository.lastDraft?.userName, 'name');
      expect(repository.lastDraft?.email, _email);
      expect(repository.lastDraft?.phoneNumber, '+20349378080');
      expect(repository.lastDraft?.address, '1 Probe Street');
    });

    test('flags an email change the backend did not store', () async {
      // The API reports success but ignores a changed `email`, so the re-read
      // returns the original address. The state must say so instead of
      // pretending the change happened.
      final repository = _FakeRepository(profile: _profile());
      final cubit = _cubit(repository);
      await cubit.load();

      await cubit.update(
        const ProfileDraft(
          userName: 'name',
          email: 'changed@example.test',
          phoneNumber: '+20349378080',
          address: '1 Probe Street',
        ),
      );

      expect(cubit.state.emailChangeIgnored, isTrue);
      expect(cubit.state.profile?.email, _email,
          reason: 'the stored address is the one displayed');
      expect(cubit.state.email, _email);
      expect(cubit.state.hasSaveFailure, isFalse,
          reason: 'the update itself was accepted');
    });

    test('does not raise the email flag when the email is unchanged',
        () async {
      final cubit = _cubit(_FakeRepository(profile: _profile()));
      await cubit.load();

      await cubit.update(
        const ProfileDraft(
          userName: 'name',
          email: _email,
          phoneNumber: '+201111111111',
          address: '1 Probe Street',
        ),
      );

      expect(cubit.state.emailChangeIgnored, isFalse);
    });

    test('does not raise the email flag when the profile has no email',
        () async {
      final cubit = _cubit(_FakeRepository(profile: _profile(email: '')));
      await cubit.load();

      await cubit.update(
        const ProfileDraft(
          userName: 'name',
          email: 'changed@example.test',
          phoneNumber: '',
          address: '',
        ),
      );

      expect(cubit.state.emailChangeIgnored, isFalse);
    });

    test('keeps the loaded profile when the save is rejected', () async {
      final repository = _FakeRepository(
        profile: _profile(),
        updateError: const FailureException(
          Failure(FailureCode.validation, debugMessage: 'تعذر التحديث'),
        ),
      );
      final cubit = _cubit(repository);
      await cubit.load();

      final emissions = await _emissionsDuring(
        cubit,
        () => cubit.update(
          const ProfileDraft(
            userName: 'name',
            email: _email,
            phoneNumber: '',
            address: '',
          ),
        ),
      );

      expect(emissions.last.hasSaveFailure, isTrue);
      expect(emissions.last.saveFailure?.code, FailureCode.validation);
      expect(emissions.last.saveFailure?.debugMessage, 'تعذر التحديث');
      expect(emissions.last.isSaving, isFalse);
      expect(emissions.last.profile?.email, _email,
          reason: 'a rejected save must not blank the screen');
      expect(repository.getCalls, 1,
          reason: 'a failed save is not followed by a re-read');
    });

    test('ignores a second submit while one is in flight', () async {
      final repository = _FakeRepository(profile: _profile());
      final cubit = _cubit(repository);
      await cubit.load();

      const draft = ProfileDraft(
        userName: 'name',
        email: _email,
        phoneNumber: '',
        address: '',
      );
      final first = cubit.update(draft);
      await cubit.update(draft);
      await first;

      expect(repository.updateCalls, 1);
    });

    test('converts an unexpected error into an unknown save failure', () async {
      final cubit = _cubit(
        _FakeRepository(
          profile: _profile(),
          updateError: StateError('boom with a secret'),
        ),
      );
      await cubit.load();

      await cubit.update(
        const ProfileDraft(
          userName: 'name',
          email: _email,
          phoneNumber: '',
          address: '',
        ),
      );

      expect(cubit.state.saveFailure?.code, FailureCode.unknown);
      expect(cubit.state.saveFailure?.debugMessage, isNot(contains('secret')));
    });
  });

  group('ProfileCubit.showProfile', () {
    test('adopts a profile obtained elsewhere without a request', () async {
      final repository = _FakeRepository(profile: _profile());
      final cubit = _cubit(repository);
      await cubit.load();

      cubit.showProfile(_profile(email: 'other@example.test'));

      expect(cubit.state.isReady, isTrue);
      expect(cubit.state.email, 'other@example.test');
      expect(repository.getCalls, 1);
    });
  });

  group('ProfileCubit.clearSaveFailure', () {
    test('clears the failure and keeps the profile', () async {
      final cubit = _cubit(
        _FakeRepository(
          profile: _profile(),
          updateError: const FailureException(Failure(FailureCode.network)),
        ),
      );
      await cubit.load();
      await cubit.update(
        const ProfileDraft(
          userName: 'name',
          email: _email,
          phoneNumber: '',
          address: '',
        ),
      );

      cubit.clearSaveFailure();

      expect(cubit.state.hasSaveFailure, isFalse);
      expect(cubit.state.saveFailure, isNull);
      expect(cubit.state.profile?.email, _email);
    });
  });

  group('ProfileCubit.reset', () {
    test('drops the profile so it cannot outlive the session', () async {
      final cubit = _cubit(_FakeRepository(profile: _profile()));
      await cubit.load();

      cubit.reset();

      expect(cubit.state.status, ProfileStatus.initial);
      expect(cubit.state.profile, isNull);
      expect(cubit.state.email, isNull);
    });
  });

  group('ProfileState', () {
    test('derives the busy flags from load and save', () {
      const loading = ProfileState(status: ProfileStatus.loading);
      expect(loading.isBusy, isTrue);
      expect(loading.isLoading, isTrue);
      expect(loading.isSaving, isFalse);

      const saving = ProfileState(status: ProfileStatus.ready, isSaving: true);
      expect(saving.isBusy, isTrue);
      expect(saving.isSaving, isTrue);
      expect(saving.isLoading, isFalse);

      const ready = ProfileState(status: ProfileStatus.ready);
      expect(ready.isBusy, isFalse);
    });

    test('separates a load failure from a save failure', () {
      const loadFailed = ProfileState(
        status: ProfileStatus.failure,
        failure: Failure(FailureCode.network),
      );
      expect(loadFailed.hasLoadFailure, isTrue);
      expect(loadFailed.hasSaveFailure, isFalse);

      const saveFailed = ProfileState(
        status: ProfileStatus.ready,
        saveFailure: Failure(FailureCode.validation),
      );
      expect(saveFailed.hasLoadFailure, isFalse);
      expect(saveFailed.hasSaveFailure, isTrue);
    });

    test('clears only what the flags ask for', () {
      const base = ProfileState(
        status: ProfileStatus.failure,
        profile: null,
        failure: Failure(FailureCode.network),
        isSaving: true,
        saveFailure: Failure(FailureCode.validation),
        emailChangeIgnored: true,
      );

      final cleared = base.copyWith(
        clearFailure: true,
        clearSaveFailure: true,
        clearEmailChangeIgnored: true,
      );

      expect(cleared.failure, isNull);
      expect(cleared.saveFailure, isNull);
      expect(cleared.emailChangeIgnored, isFalse);
      expect(cleared.isSaving, isTrue, reason: 'untouched fields survive');
      expect(cleared.status, ProfileStatus.failure);
    });

    test('has value equality', () {
      final a = ProfileState(status: ProfileStatus.ready, profile: _profile());
      final b = ProfileState(status: ProfileStatus.ready, profile: _profile());

      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a == b, isTrue);
    });
  });
}

Future<List<ProfileState>> _emissionsDuring(
  ProfileCubit cubit,
  Future<void> Function() action,
) async {
  final emissions = <ProfileState>[];
  final subscription = cubit.stream.listen(emissions.add);
  await action();
  await Future<void>.delayed(Duration.zero);
  await subscription.cancel();
  return emissions;
}

ProfileCubit _cubit(_FakeRepository repository) {
  return ProfileCubit(
    getProfileUseCase: GetProfileUseCase(repository),
    updateProfileUseCase: UpdateProfileUseCase(repository),
  );
}

class _FakeRepository implements ProfileRepository {
  _FakeRepository({this.profile, this.getError, this.updateError});

  final UserProfile? profile;
  final Object? getError;
  final Object? updateError;

  int getCalls = 0;
  int updateCalls = 0;
  ProfileDraft? lastDraft;

  @override
  Future<UserProfile> getProfile() async {
    getCalls++;
    await Future<void>.delayed(Duration.zero);
    final error = getError;
    if (error != null) {
      throw error;
    }
    return profile!;
  }

  @override
  Future<void> updateProfile({required ProfileDraft draft}) async {
    updateCalls++;
    lastDraft = draft;
    await Future<void>.delayed(Duration.zero);
    final error = updateError;
    if (error != null) {
      throw error;
    }
  }
}
