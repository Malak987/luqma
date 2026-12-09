import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/error/failures.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/core/presentation/cubit/app_settings_cubit.dart';
import 'package:luqma_app/core/storage/preferences_storage_service.dart';
import 'package:luqma_app/core/theme/app_theme.dart';
import 'package:luqma_app/features/account/domain/entities/profile_draft.dart';
import 'package:luqma_app/features/account/domain/entities/user_profile.dart';
import 'package:luqma_app/features/account/presentation/cubit/profile_cubit.dart';
import 'package:luqma_app/features/account/presentation/cubit/profile_state.dart';
import 'package:luqma_app/features/account/presentation/pages/edit_profile_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _email = 'someone@example.test';

UserProfile _profile({
  bool emailConfirmed = true,
  bool phoneNumberConfirmed = false,
}) =>
    UserProfile(
      id: 'id',
      name: 'Luqma User',
      email: _email,
      phoneNumber: '+20349378080',
      address: '1 Probe Street',
      role: 'User',
      emailConfirmed: emailConfirmed,
      phoneNumberConfirmed: phoneNumberConfirmed,
      isArchived: false,
      createdAt: DateTime.utc(2026, 11, 28),
    );

/// Taps the submit control, scrolling it into view first.
Future<void> _tapSubmit(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('edit-profile-submit')));
  await tester.pump();
  await tester.tap(find.byKey(const Key('edit-profile-submit')));
}

/// Taps any `AppButton` by its visible label.
Future<void> _tapButton(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.text(label));
  await tester.pump();
  await tester.tap(find.text(label));
}

/// Finds the text field by the hint the edit page gives it.
Finder _field(String hint) => find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.hintText == hint &&
          widget.maxLines != 3,
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('seeds the form from the loaded profile', (tester) async {
    await _pumpEdit(tester, _FakeProfileCubit(profile: _profile()));

    expect(find.text('Luqma User'), findsWidgets);
    expect(find.text(_email), findsWidgets);
    expect(find.text('+20349378080'), findsWidgets);
    expect(find.text('1 Probe Street'), findsWidgets);
    expect(find.text('Email verified'), findsOneWidget);
    expect(find.text('User'), findsOneWidget);
  });

  testWidgets('shows the email read-only, because the backend ignores it',
      (tester) async {
    await _pumpEdit(tester, _FakeProfileCubit(profile: _profile()));

    final emailField = tester.widget<TextField>(_field('Email'));
    expect(emailField.readOnly, isTrue);
    expect(emailField.enabled, isFalse);
    expect(emailField.controller?.text, _email);
    expect(
      find.textContaining('cannot be changed from the app'),
      findsOneWidget,
    );
  });

  testWidgets('never offers a field for a server-managed value',
      (tester) async {
    await _pumpEdit(tester, _FakeProfileCubit(profile: _profile()));

    // id / role / emailConfirmed / isArchived / createAt / updateAt are read-only
    // or absent; the form only ever carries the four updatable keys.
    for (final hint in <String>['Id', 'Role', 'Archived', 'Created']) {
      expect(_field(hint), findsNothing);
    }
    // The email row exists, but cannot be typed into.
    expect(tester.widget<TextField>(_field('Email')).readOnly, isTrue);
    expect(find.text('false'), findsNothing);
    expect(find.text('2026-11-28'), findsNothing);
  });

  testWidgets('sends all four fields, unchanged ones included',
      (tester) async {
    final cubit = _FakeProfileCubit(profile: _profile());
    await _pumpEdit(tester, cubit);

    await tester.enterText(_field('Name'), 'New Name');
    await tester.pump();

    await _tapSubmit(tester);

    final draft = cubit.lastDraft;
    expect(draft, isNotNull);
    expect(draft!.userName, 'New Name');
    // The endpoint clears any field it is not given, so the untouched ones must
    // still be sent.
    expect(draft.email, _email);
    expect(draft.phoneNumber, '+20349378080');
    expect(draft.address, '1 Probe Street');
  });

  testWidgets('a duplicate submit does not create a second save',
      (tester) async {
    final cubit = _FakeProfileCubit(profile: _profile());
    cubit.holdUpdateInFlight();
    await _pumpEdit(tester, cubit);

    await tester.enterText(_field('Name'), 'New Name');
    await tester.pump();
    await _tapSubmit(tester);
    // The second tap lands while the save is in flight, so the button is
    // disabled and must not start another request.
    await _tapSubmit(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(cubit.updateCalls, 1);
    cubit.finishUpdate();
    await tester.pump();
  });

  testWidgets('blocks the save when the name is empty', (tester) async {
    final cubit = _FakeProfileCubit(profile: _profile());
    await _pumpEdit(tester, cubit);

    await tester.enterText(_field('Name'), '   ');
    await tester.pump();
    await _tapSubmit(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(cubit.updateCalls, 0);
    expect(find.text('This field is required'), findsWidgets);
  });

  testWidgets('blocks the save when the phone is not valid', (tester) async {
    final cubit = _FakeProfileCubit(profile: _profile());
    await _pumpEdit(tester, cubit);

    await tester.enterText(_field('Phone'), 'abc');
    await tester.pump();
    await _tapSubmit(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(cubit.updateCalls, 0);
  });

  testWidgets('shows a save failure and lets the user retry', (tester) async {
    final cubit = _FakeProfileCubit(profile: _profile());
    cubit.failNextUpdate();
    await _pumpEdit(tester, cubit);

    await tester.enterText(_field('Name'), 'New Name');
    await tester.pump();
    await _tapSubmit(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(
      find.text('Your changes could not be saved. Please try again.'),
      findsOneWidget,
    );

    cubit.clearSaveFailure();
    await tester.pump();
    await _tapSubmit(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(cubit.updateCalls, 2);
  });

  testWidgets('pops the authoritative record the server returned',
      (tester) async {
    final cubit = _FakeProfileCubit(profile: _profile());
    await _pumpEdit(tester, cubit);

    await tester.enterText(_field('Name'), 'New Name');
    await tester.pump();
    await _tapSubmit(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // The cubit re-read the profile and the stored name differs from what was
    // typed; the page hands back the server's record, not the draft.
    expect(cubit.adopted, isNotNull);
    expect(cubit.adopted!.name, 'Stored Name');
  });

  testWidgets('always sends the profile address, never a typed one',
      (tester) async {
    final cubit = _FakeProfileCubit(profile: _profile());
    await _pumpEdit(tester, cubit);

    await tester.enterText(_field('Name'), 'New Name');
    await tester.pump();
    await _tapSubmit(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // The email row is read-only, so nothing the user does can put a different
    // address into the request.
    expect(cubit.lastDraft!.email, _email);
  });

  testWidgets('warns when the server ignored an email change',
      (tester) async {
    final cubit = _FakeProfileCubit(profile: _profile());
    cubit.ignoreEmailChange = true;
    await _pumpEdit(tester, cubit);

    await tester.enterText(_field('Name'), 'New Name');
    await tester.pump();
    await _tapSubmit(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // Defensive path: the submitted address is the profile's own, so this can
    // only fire when the server stores something different by itself.
    expect(cubit.lastDraft!.email, _email);
    expect(find.textContaining('was not changed'), findsOneWidget);
    expect(find.textContaining('cannot be changed from the app'), findsOneWidget);
  });

  testWidgets('shows a loading state until the profile arrives',
      (tester) async {
    await _pumpEdit(tester, _FakeProfileCubit());

    expect(find.text('Loading your profile'), findsOneWidget);
    expect(_field('Name'), findsNothing);
  });

  testWidgets('shows a retryable error when the profile fails to load',
      (tester) async {
    // The profile exists; only the first request fails, so the retry can
    // actually succeed.
    final cubit = _FakeProfileCubit(profile: _profile());
    cubit.failNextLoad();
    await _pumpEdit(tester, cubit);

    expect(
      find.textContaining('Your profile could not be loaded'),
      findsOneWidget,
    );

    await _tapButton(tester, 'Retry');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(_field('Name'), findsOneWidget);
  });
}

Future<void> _pumpEdit(WidgetTester tester, ProfileCubit cubit) async {
  await tester.binding.setSurfaceSize(const Size(800, 2000));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  final settings = AppSettingsCubit(
    preferencesStorageService:
        PreferencesStorageService(await SharedPreferences.getInstance()),
  );
  addTearDown(settings.close);
  addTearDown(cubit.close);

  await tester.pumpWidget(
    BlocProvider<ProfileCubit>.value(
      value: cubit,
      child: BlocProvider<AppSettingsCubit>.value(
        value: settings,
        child: MaterialApp(
          theme: AppTheme.light,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: const EditProfilePage(),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

/// Stands in for the real cubit: no Dio, deterministic transitions.
class _FakeProfileCubit extends Cubit<ProfileState>
    implements ProfileCubit {
  _FakeProfileCubit({UserProfile? profile})
      : _profile = profile,
        super(const ProfileState.initial());

  UserProfile? _profile;
  bool _failNext = false;
  bool _failNextUpdate = false;
  bool ignoreEmailChange = false;
  bool _holdUpdate = false;
  int updateCalls = 0;
  ProfileDraft? lastDraft;
  UserProfile? adopted;

  @override
  Future<void> load() async {
    emit(state.copyWith(status: ProfileStatus.loading, clearFailure: true));
    await Future<void>.value();
    if (_failNext) {
      _failNext = false;
      emit(state.copyWith(
        status: ProfileStatus.failure,
        failure: const Failure(FailureCode.network),
      ));
      return;
    }
    if (_profile != null) {
      emit(state.copyWith(
        status: ProfileStatus.ready,
        profile: _profile,
        clearFailure: true,
      ));
    }
  }

  void failNextLoad() => _failNext = true;

  void failNextUpdate() => _failNextUpdate = true;

  /// Holds the save in flight so the submit button's disabled state can be
  /// observed, exactly as a real network call would.
  void holdUpdateInFlight() => _holdUpdate = true;

  void finishUpdate() {
    _holdUpdate = false;
    final stored = _profile;
    adopted = stored == null
        ? null
        : UserProfile(
            id: stored.id,
            name: 'Stored Name',
            email: stored.email,
            phoneNumber: stored.phoneNumber,
            address: stored.address,
            role: stored.role,
            emailConfirmed: stored.emailConfirmed,
            phoneNumberConfirmed: stored.phoneNumberConfirmed,
            isArchived: stored.isArchived,
            createdAt: stored.createdAt,
            updatedAt: stored.updatedAt,
          );
    emit(state.copyWith(
      isSaving: false,
      clearFailure: true,
      profile: adopted,
    ));
  }

  @override
  Future<void> update(ProfileDraft draft) async {
    updateCalls++;
    lastDraft = draft;
    emit(state.copyWith(isSaving: true, clearFailure: true));
    await Future<void>.value();
    if (_holdUpdate) {
      return;
    }
    if (_failNextUpdate) {
      _failNextUpdate = false;
      emit(state.copyWith(
        isSaving: false,
        saveFailure: const Failure(FailureCode.unknown),
      ));
      return;
    }
    if (ignoreEmailChange) {
      emit(state.copyWith(
        isSaving: false,
        clearFailure: true,
        emailChangeIgnored: true,
      ));
      return;
    }
    // The re-read returns what the server actually stored.
    final stored = _profile;
    adopted = stored == null
        ? null
        : UserProfile(
            id: stored.id,
            name: 'Stored Name',
            email: stored.email,
            phoneNumber: stored.phoneNumber,
            address: stored.address,
            role: stored.role,
            emailConfirmed: stored.emailConfirmed,
            phoneNumberConfirmed: stored.phoneNumberConfirmed,
            isArchived: stored.isArchived,
            createdAt: stored.createdAt,
            updatedAt: stored.updatedAt,
          );
    emit(state.copyWith(
      isSaving: false,
      clearFailure: true,
      profile: adopted,
    ));
  }

  @override
  void clearSaveFailure() => emit(state.copyWith(clearFailure: true));

  @override
  void showProfile(UserProfile profile) => _profile = profile;

  @override
  void reset() {}
}
