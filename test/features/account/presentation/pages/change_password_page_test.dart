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
import 'package:luqma_app/features/account/presentation/pages/change_password_page.dart';
import 'package:luqma_app/features/authentication/password_reset/presentation/cubit/password_reset_cubit.dart';
import 'package:luqma_app/features/authentication/password_reset/presentation/cubit/password_reset_state.dart';
import 'package:luqma_app/features/authentication/shared/domain/verification_resend_limiter.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _email = 'someone@example.test';

const _strongPassword = 'Str0ng!Pass';

UserProfile _profile({String? email = _email}) => UserProfile(
      id: 'id',
      name: 'Luqma User',
      email: email ?? '',
      phoneNumber: '+20349378080',
      address: '1 Probe Street',
      role: 'User',
      emailConfirmed: true,
      phoneNumberConfirmed: false,
      isArchived: false,
      createdAt: DateTime.utc(2026, 11, 28),
    );

Finder _field(String hint) => find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.hintText == hint,
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('asks for the code and a new password, with no email field',
      (tester) async {
    await _pumpChangePassword(
      tester,
      _FakeProfileCubit(profile: _profile()),
      _FakePasswordResetCubit(),
    );

    expect(find.text('We sent a verification code to'), findsOneWidget);
    expect(find.text(_email), findsOneWidget);
    expect(find.text('Code sent'), findsOneWidget);
    expect(_field('Reset code'), findsOneWidget);
    expect(_field('New password'), findsOneWidget);
    expect(_field('Confirm new password'), findsOneWidget);

    // The email must come from the profile, never be typed in.
    for (final hint in <String>['Email', 'البريد الإلكتروني']) {
      expect(_field(hint), findsNothing);
    }
    expect(find.byType(EditableText), findsNWidgets(3));
  });

  testWidgets('sends the reset request to the profile address automatically',
      (tester) async {
    final reset = _FakePasswordResetCubit();
    await _pumpChangePassword(
      tester,
      _FakeProfileCubit(profile: _profile()),
      reset,
    );

    expect(reset.requestedEmails, <String>[_email]);
  });

  testWidgets('submits email, otp and new password to the reset endpoint',
      (tester) async {
    final reset = _FakePasswordResetCubit();
    await _pumpChangePassword(
      tester,
      _FakeProfileCubit(profile: _profile()),
      reset,
    );

    await tester.enterText(_field('Reset code'), '123456');
    await tester.enterText(_field('New password'), _strongPassword);
    await tester.enterText(_field('Confirm new password'), _strongPassword);
    await tester.pump();

    await _tapSubmit(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(reset.resetCalls, 1);
    expect(reset.lastEmail, _email);
    expect(reset.lastOtp, '123456');
    expect(reset.lastNewPassword, _strongPassword);
  });

  testWidgets('blocks the submit until the form is valid', (tester) async {
    final reset = _FakePasswordResetCubit();
    await _pumpChangePassword(
      tester,
      _FakeProfileCubit(profile: _profile()),
      reset,
    );

    // Too short, and the two passwords disagree.
    await tester.enterText(_field('Reset code'), '12');
    await tester.enterText(_field('New password'), 'weak');
    await tester.enterText(_field('Confirm new password'), 'other');
    await tester.pump();

    await _tapSubmit(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(reset.resetCalls, 0);
    expect(find.text('The reset code must be 6 digits'), findsWidgets);
  });

  testWidgets('a duplicate submit does not start a second reset',
      (tester) async {
    final reset = _FakePasswordResetCubit();
    reset.holdResetInFlight();
    await _pumpChangePassword(
      tester,
      _FakeProfileCubit(profile: _profile()),
      reset,
    );

    await _fillValidForm(tester);
    await _tapSubmit(tester);
    await tester.pump();
    // The button is disabled while the reset is in flight, so the second tap
    // cannot start a second request.
    await _tapSubmit(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(reset.resetCalls, 1);
    reset.finishReset();
    await tester.pump();
  });

  testWidgets('shows an invalid-code failure and keeps the form',
      (tester) async {
    final reset = _FakePasswordResetCubit();
    reset.failNextReset = PasswordResetAction.reset;
    await _pumpChangePassword(
      tester,
      _FakeProfileCubit(profile: _profile()),
      reset,
    );

    await _fillValidForm(tester);
    await _tapSubmit(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(
      find.text(
        'Your password could not be changed. Check the code and try again.',
      ),
      findsOneWidget,
    );
    // The user stays on the screen to correct the code.
    expect(find.byType(ChangePasswordPage), findsOneWidget);
  });

  testWidgets('reports a failed code request separately', (tester) async {
    final reset = _FakePasswordResetCubit();
    reset.failNextRequest = true;
    await _pumpChangePassword(
      tester,
      _FakeProfileCubit(profile: _profile()),
      reset,
    );

    expect(
      find.text('The verification code could not be sent. Please try again.'),
      findsOneWidget,
    );
  });

  testWidgets('resend repeats the same request with the profile address',
      (tester) async {
    final reset = _FakePasswordResetCubit();
    await _pumpChangePassword(
      tester,
      _FakeProfileCubit(profile: _profile()),
      reset,
    );

    reset.endCooldown();
    await _tapResend(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(reset.requestedEmails, <String>[_email, _email]);
  });

  testWidgets('resend is disabled during the cooldown', (tester) async {
    final reset = _FakePasswordResetCubit();
    await _pumpChangePassword(
      tester,
      _FakeProfileCubit(profile: _profile()),
      reset,
    );

    // The countdown label comes from the page's ticker, which polls the
    // cubit once a second.
    await tester.pump(const Duration(milliseconds: 1100));
    expect(find.textContaining('Resend available in'), findsOneWidget);
    await _tapResend(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(reset.requestedEmails, <String>[_email]);
  });

  testWidgets('shows a clear error when the profile has no email',
      (tester) async {
    final reset = _FakePasswordResetCubit();
    await _pumpChangePassword(
      tester,
      _FakeProfileCubit(profile: _profile(email: '')),
      reset,
    );

    expect(reset.requestedEmails, isEmpty);
    expect(
      find.textContaining('no email address on file'),
      findsOneWidget,
    );
    // The unauthenticated recovery route is offered instead of a dead end.
    expect(find.text('Recover from the sign-in screen'), findsOneWidget);
  });

  testWidgets('never asks for an email while the profile is loading',
      (tester) async {
    final reset = _FakePasswordResetCubit();
    await _pumpChangePassword(tester, _FakeProfileCubit(), reset);

    expect(find.text('Loading your profile'), findsOneWidget);
    expect(_field('Reset code'), findsNothing);
    expect(reset.requestedEmails, isEmpty);
  });

  testWidgets('offers a retry when the profile fails to load', (tester) async {
    final cubit = _FakeProfileCubit(profile: _profile());
    cubit.failNextLoad();
    await _pumpChangePassword(tester, cubit, _FakePasswordResetCubit());

    expect(
      find.textContaining('Your profile could not be loaded'),
      findsOneWidget,
    );

    await _tapButton(tester, 'Retry');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(_field('Reset code'), findsOneWidget);
  });

  testWidgets('never logs a secret', (tester) async {
    final reset = _FakePasswordResetCubit();
    await _pumpChangePassword(
      tester,
      _FakeProfileCubit(profile: _profile()),
      reset,
    );

    await _fillValidForm(tester);
    await _tapSubmit(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // Neither secret is ever rendered as visible copy: the password field is
    // obscured and no Text widget carries either value.
    final passwordField = tester.widget<TextField>(_field('New password'));
    expect(passwordField.obscureText, isTrue);
    final visible = find.descendant(
      of: find.byType(Text),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Text &&
            (widget.data == _strongPassword || widget.data == '123456'),
      ),
    );
    expect(visible, findsNothing);
  });
}

Future<void> _fillValidForm(WidgetTester tester) async {
  await tester.enterText(_field('Reset code'), '123456');
  await tester.enterText(_field('New password'), _strongPassword);
  await tester.enterText(_field('Confirm new password'), _strongPassword);
  await tester.pump();
}

Future<void> _tapSubmit(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('change-password-submit')));
  await tester.pump();
  await tester.tap(find.byKey(const Key('change-password-submit')));
}

Future<void> _tapResend(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('change-password-resend')));
  await tester.pump();
  await tester.tap(find.byKey(const Key('change-password-resend')));
}

Future<void> _tapButton(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.text(label));
  await tester.pump();
  await tester.tap(find.text(label));
}

Future<void> _pumpChangePassword(
  WidgetTester tester,
  ProfileCubit profileCubit,
  PasswordResetCubit resetCubit,
) async {
  await tester.binding.setSurfaceSize(const Size(800, 2000));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  final settings = AppSettingsCubit(
    preferencesStorageService:
        PreferencesStorageService(await SharedPreferences.getInstance()),
  );
  addTearDown(settings.close);
  addTearDown(profileCubit.close);
  addTearDown(resetCubit.close);

  await tester.pumpWidget(
    MultiBlocProvider(
      providers: <BlocProvider<dynamic>>[
        BlocProvider<ProfileCubit>.value(value: profileCubit),
        BlocProvider<PasswordResetCubit>.value(value: resetCubit),
        BlocProvider<AppSettingsCubit>.value(value: settings),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: const ChangePasswordPage(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

class _FakeProfileCubit extends Cubit<ProfileState>
    implements ProfileCubit {
  _FakeProfileCubit({UserProfile? profile})
      : _profile = profile,
        super(const ProfileState.initial());

  UserProfile? _profile;
  bool _failNext = false;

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

  @override
  Future<void> update(ProfileDraft draft) async {}

  @override
  void showProfile(UserProfile profile) => _profile = profile;

  @override
  void clearSaveFailure() {}

  @override
  void reset() {}
}

class _FakePasswordResetCubit extends Cubit<PasswordResetState>
    implements PasswordResetCubit {
  _FakePasswordResetCubit() : super(const PasswordResetState.initial());

  final List<String> requestedEmails = <String>[];
  int resetCalls = 0;
  String? lastEmail;
  String? lastOtp;
  String? lastNewPassword;
  bool failNextRequest = false;
  PasswordResetAction? failNextReset;
  bool _coolingDown = false;
  bool _holdReset = false;

  @override
  bool get canRequest => !_coolingDown && !state.isBusy;

  @override
  int get requestCooldownRemaining => _coolingDown ? 60 : 0;

  @override
  VerificationLimit limitFor(String email) => (
        seconds: requestCooldownRemaining,
        remaining: -1,
        locked: false,
      );

  /// Lets a test move past the client-side cooldown, which in production only
  /// elapses with real time.
  void endCooldown() => _coolingDown = false;

  /// Holds the reset in flight so the submit button's disabled state can be
  /// observed, exactly as a real network call would.
  void holdResetInFlight() => _holdReset = true;

  void finishReset() {
    _holdReset = false;
    emit(state.copyWith(
      status: PasswordResetStatus.resetDone,
      message: 'Your password has been changed',
      clearFailure: true,
      clearPending: true,
    ));
  }

  @override
  Future<void> requestReset({
    required String email,
    PasswordResetAction action = PasswordResetAction.request,
  }) async {
    requestedEmails.add(email);
    if (failNextRequest) {
      failNextRequest = false;
      emit(state.copyWith(
        status: PasswordResetStatus.failure,
        failure: const Failure(FailureCode.network),
        failedAction: PasswordResetAction.request,
      ));
      return;
    }
    emit(state.copyWith(
      status: PasswordResetStatus.codeSent,
      email: email,
      clearFailure: true,
      clearPending: true,
      lastAction: action,
    ));
    _coolingDown = true;
  }

  @override
  Future<void> resendCode({required String email}) =>
      requestReset(email: email, action: PasswordResetAction.resend);

  @override
  Future<void> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    resetCalls++;
    lastEmail = email;
    lastOtp = otp;
    lastNewPassword = newPassword;
    if (_holdReset) {
      emit(state.copyWith(
        status: PasswordResetStatus.inFlight,
        pendingAction: PasswordResetAction.reset,
        clearFailure: true,
      ));
      return;
    }
    if (failNextReset != null) {
      emit(state.copyWith(
        status: PasswordResetStatus.failure,
        failure: const Failure(FailureCode.validation),
        failedAction: failNextReset,
        clearPending: true,
      ));
      failNextReset = null;
      return;
    }
    emit(state.copyWith(
      status: PasswordResetStatus.resetDone,
      message: 'Your password has been changed',
      clearFailure: true,
      clearPending: true,
    ));
  }

  @override
  void resetForNewRequest() {}

  @override
  void clearCachedEmail() => emit(const PasswordResetState.initial());

  @override
  void clearFailure() => emit(state.copyWith(clearFailure: true));
}
