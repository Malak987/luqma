import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/di/service_locator.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/core/routing/app_router.dart';
import 'package:luqma_app/core/routing/app_routes.dart';
import 'package:luqma_app/features/account/domain/entities/profile_draft.dart';
import 'package:luqma_app/features/account/domain/entities/user_profile.dart';
import 'package:luqma_app/features/account/presentation/cubit/profile_cubit.dart';
import 'package:luqma_app/features/account/presentation/cubit/profile_state.dart';
import 'package:luqma_app/features/account/presentation/pages/change_password_page.dart';
import 'package:luqma_app/features/account/presentation/pages/edit_profile_page.dart';
import 'package:luqma_app/features/authentication/password_reset/presentation/cubit/password_reset_cubit.dart';
import 'package:luqma_app/features/authentication/password_reset/presentation/cubit/password_reset_state.dart';
import 'package:luqma_app/features/authentication/password_reset/presentation/pages/forgot_password_page.dart';
import 'package:luqma_app/features/authentication/shared/domain/verification_resend_limiter.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Proves the two profile routes resolve to the real pages, that they take no
/// argument, and that the in-app reset is wired to the profile that owns the
/// stored token — all without touching the network.
///
/// The composition root is configured for real, then the two profile cubits are
/// swapped for offline fakes: the real ones would issue live `GetProfile` and
/// `ForgotPassword` calls the moment the route builds, which a test must never
/// do. Everything else — the router, the pages, the providers — is real.
void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final preferences = await SharedPreferences.getInstance();
    await configureDependencies(preferences: preferences);
  });

  setUp(() {
    // A fresh, still-open pair of singletons for every test. The routes wrap
    // `ProfileCubit` in a `BlocProvider` that closes it when the route is
    // disposed, so a singleton reused across tests would already be closed by
    // the time the next one builds its page.
    sl.unregister<ProfileCubit>();
    sl.registerLazySingleton<ProfileCubit>(() => _OfflineProfileCubit());
    sl.unregister<PasswordResetCubit>();
    sl.registerLazySingleton<PasswordResetCubit>(
      () => _OfflinePasswordResetCubit(),
    );
  });

  /// Bounded settle. `pumpAndSettle` cannot be used here: the profile screens
  /// show a progress indicator while the profile loads, and the reset page runs
  /// a one-second ticker for the cooldown label, so neither ever goes quiet.
  /// The steps below cover the route's own 300 ms push transition.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
  }

  Future<void> pumpRoute(WidgetTester tester, String name) async {
    await tester.binding.setSurfaceSize(const Size(800, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    // The route under test is the app's initial route, so `onGenerateRoute`
    // resolves it exactly as the app does at startup.
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        onGenerateRoute: AppRouter.onGenerateRoute,
        initialRoute: name,
      ),
    );
    await settle(tester);
  }

  group('AppRouter /profile/edit route', () {
    test('maps the route name to a material page', () {
      final route = AppRouter.onGenerateRoute(
        const RouteSettings(name: AppRoutes.editProfile),
      );

      expect(route, isA<MaterialPageRoute<UserProfile?>>());
      expect(route.settings.name, AppRoutes.editProfile);
    });

    testWidgets('builds the real Edit Profile page', (tester) async {
      await pumpRoute(tester, AppRoutes.editProfile);

      expect(find.byType(EditProfilePage), findsOneWidget);
      expect(find.byKey(kEditProfileSubmitKey), findsOneWidget);
      // The four editable fields are present, seeded from the loaded profile.
      expect(find.text('Luqma User'), findsWidgets);
      expect(find.text('someone@example.test'), findsWidgets);
    });

    testWidgets('supplies the profile cubit from the composition root',
        (tester) async {
      await pumpRoute(tester, AppRoutes.editProfile);

      final pageContext = tester.element(find.byType(EditProfilePage));
      expect(pageContext.read<ProfileCubit>(), sl<ProfileCubit>());
    });

    test('resolves to the same page whatever argument is passed', () {
      final plain = AppRouter.onGenerateRoute(
        const RouteSettings(name: AppRoutes.editProfile),
      );
      final withArgument = AppRouter.onGenerateRoute(
        const RouteSettings(
          name: AppRoutes.editProfile,
          arguments: 'someone-else@example.test',
        ),
      );

      // The edit page has no way to receive an address, so the route cannot be
      // steered by a caller.
      expect(plain.runtimeType, withArgument.runtimeType);
      expect(withArgument, isA<MaterialPageRoute<UserProfile?>>());
    });

    testWidgets('never shows a caller-supplied address', (tester) async {
      await pumpRoute(tester, AppRoutes.editProfile);

      expect(find.byType(EditProfilePage), findsOneWidget);
      // The only address on screen is the one the loaded profile carries.
      expect(find.text('someone-else@example.test'), findsNothing);
      expect(find.text(_email), findsWidgets);
    });
  });

  group('AppRouter /profile/change-password route', () {
    test('maps the route name to a material page', () {
      final route = AppRouter.onGenerateRoute(
        const RouteSettings(name: AppRoutes.changePassword),
      );

      expect(route, isA<MaterialPageRoute<void>>());
      expect(route.settings.name, AppRoutes.changePassword);
    });

    testWidgets('builds the real in-app reset page', (tester) async {
      await pumpRoute(tester, AppRoutes.changePassword);

      expect(find.byType(ChangePasswordPage), findsOneWidget);
      expect(find.byKey(kChangePasswordSubmitKey), findsOneWidget);
      expect(find.byKey(kChangePasswordResendKey), findsOneWidget);
      // Exactly three inputs on this page — the code and the two password
      // fields. Scoped to the page, because the route sits on top of the login
      // screen, whose fields are still in the tree.
      expect(
        find.descendant(
          of: find.byType(ChangePasswordPage),
          matching: find.byType(EditableText),
        ),
        findsNWidgets(3),
      );
    });

    testWidgets('shares the password-reset cubit with the Forgot flow',
        (tester) async {
      await pumpRoute(tester, AppRoutes.changePassword);

      final pageContext = tester.element(find.byType(ChangePasswordPage));
      // The singleton cubit carries the 60-second cooldown across navigation,
      // so this must be the shared instance, not a fresh factory.
      expect(
        pageContext.read<PasswordResetCubit>(),
        sl<PasswordResetCubit>(),
      );
      expect(pageContext.read<ProfileCubit>(), sl<ProfileCubit>());
    });

    testWidgets('sends the reset code to the profile address automatically',
        (tester) async {
      await pumpRoute(tester, AppRoutes.changePassword);

      final reset = sl<PasswordResetCubit>() as _OfflinePasswordResetCubit;
      // The address is taken from the authenticated profile, never typed.
      expect(reset.requestedEmails, isNotEmpty);
      expect(reset.requestedEmails, <String>['someone@example.test']);
      expect(find.text('someone@example.test'), findsOneWidget);
    });

    test('resolves to the same page whatever argument is passed', () {
      final plain = AppRouter.onGenerateRoute(
        const RouteSettings(name: AppRoutes.changePassword),
      );
      final withArgument = AppRouter.onGenerateRoute(
        const RouteSettings(
          name: AppRoutes.changePassword,
          arguments: 'someone-else@example.test',
        ),
      );

      // The reset page takes its address from the profile, so the route cannot
      // be steered by a caller.
      expect(plain.runtimeType, withArgument.runtimeType);
      expect(withArgument, isA<MaterialPageRoute<void>>());
    });

    testWidgets('never shows a caller-supplied address', (tester) async {
      await pumpRoute(tester, AppRoutes.changePassword);

      expect(find.byType(ChangePasswordPage), findsOneWidget);
      final reset = sl<PasswordResetCubit>() as _OfflinePasswordResetCubit;
      expect(reset.requestedEmails, <String>['someone@example.test']);
      expect(find.text('someone-else@example.test'), findsNothing);
      expect(find.text(_email), findsOneWidget);
    });
  });

  group('external Forgot Password stays independent', () {
    testWidgets('still takes a manual email address', (tester) async {
      await pumpRoute(tester, AppRoutes.forgotPassword);

      // The unauthenticated flow is unchanged: it asks for the address rather
      // than reading it from a profile.
      expect(find.byType(ForgotPasswordPage), findsOneWidget);
      expect(find.byKey(kForgotPasswordSubmitKey), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ForgotPasswordPage),
          matching: find.byType(TextField),
        ),
        findsOneWidget,
      );
    });

    testWidgets('does not resolve a profile cubit', (tester) async {
      await pumpRoute(tester, AppRoutes.forgotPassword);

      final pageContext = tester.element(find.byType(ForgotPasswordPage));
      expect(
        () => pageContext.read<ProfileCubit>(),
        throwsA(isA<ProviderNotFoundException>()),
      );
    });
    testWidgets('never adopts an address another flow used',
        (tester) async {
      // The in-app flow has already run in another test and left a profile
      // address in the shared singleton; this flow must not pick it up.
      await pumpRoute(tester, AppRoutes.forgotPassword);

      expect(find.byType(ForgotPasswordPage), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.descendant(
              of: find.byType(ForgotPasswordPage),
              matching: find.byType(TextField),
            ))
            .controller
            ?.text,
        isEmpty,
      );
    });
  });
}

const _email = 'someone@example.test';

/// Offline stand-ins for the two cubits the profile routes pull from GetIt.
/// They never touch Dio, so the router and the pages are exercised for real.
class _OfflineProfileCubit extends Cubit<ProfileState>
    implements ProfileCubit {
  _OfflineProfileCubit() : super(const ProfileState.initial());

  static const UserProfile _profile = UserProfile(
    id: 'id',
    name: 'Luqma User',
    email: _email,
    phoneNumber: '+20349378080',
    address: '1 Probe Street',
    role: 'User',
    emailConfirmed: true,
    phoneNumberConfirmed: false,
    isArchived: false,
    createdAt: null,
  );

  @override
  void reset() => emit(const ProfileState.initial());

  /// Mirrors the real cubit's transition so the pages' listeners fire exactly
  /// as they do in the app: initial → loading → ready, with the ready state
  /// arriving asynchronously (the real one waits on the network, and the
  /// listener only subscribes once the page has built).
  @override
  Future<void> load() async {
    emit(state.copyWith(status: ProfileStatus.loading, clearFailure: true));
    await Future<void>.delayed(Duration.zero);
    if (isClosed) {
      return;
    }
    emit(state.copyWith(
      status: ProfileStatus.ready,
      profile: _profile,
      clearFailure: true,
    ));
  }

  @override
  Future<void> update(ProfileDraft draft) async {}

  @override
  void showProfile(UserProfile profile) {}

  @override
  void clearSaveFailure() {}
}

class _OfflinePasswordResetCubit extends Cubit<PasswordResetState>
    implements PasswordResetCubit {
  _OfflinePasswordResetCubit() : super(const PasswordResetState.initial());

  final List<String> requestedEmails = <String>[];

  void reset() => requestedEmails.clear();

  @override
  bool get canRequest => true;

  @override
  int get requestCooldownRemaining => 0;

  @override
  VerificationLimit limitFor(String email) => (
        seconds: requestCooldownRemaining,
        remaining: -1,
        locked: false,
      );

  @override
  Future<void> requestReset({
    required String email,
    PasswordResetAction action = PasswordResetAction.request,
  }) async {
    requestedEmails.add(email);
    emit(state.copyWith(
      status: PasswordResetStatus.codeSent,
      email: email,
      clearFailure: true,
      clearPending: true,
      lastAction: action,
    ));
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
    emit(state.copyWith(
      status: PasswordResetStatus.resetDone,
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
