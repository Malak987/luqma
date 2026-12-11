import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/di/service_locator.dart';
import 'package:luqma_app/core/error/failures.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/core/presentation/cubit/app_settings_cubit.dart';
import 'package:luqma_app/core/routing/app_routes.dart';
import 'package:luqma_app/core/storage/preferences_storage_service.dart';
import 'package:luqma_app/core/storage/secure_storage_service.dart';
import 'package:luqma_app/core/theme/app_theme.dart';
import 'package:luqma_app/features/account/domain/entities/profile_draft.dart';
import 'package:luqma_app/features/account/domain/entities/user_profile.dart';
import 'package:luqma_app/features/account/domain/repositories/account_deletion_repository.dart';
import 'package:luqma_app/features/account/presentation/cubit/profile_cubit.dart';
import 'package:luqma_app/features/account/presentation/cubit/profile_state.dart';
import 'package:luqma_app/features/account/presentation/pages/account_page.dart';
import 'package:luqma_app/features/authentication/presentation/cubit/auth_session_cubit.dart';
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

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('deletion requires the phrase and can be cancelled',
      (tester) async {
    final deletion = _UnusedAccountDeletionRepository();
    sl.registerSingleton<AccountDeletionRepository>(deletion);
    addTearDown(() => sl.unregister<AccountDeletionRepository>());
    final session = AuthSessionCubit(
      accountDeletion: deletion,
      secureStorageService: SecureStorageService(const FlutterSecureStorage()),
    );
    addTearDown(session.close);
    await _pumpAccount(tester, _FakeProfileCubit(profile: _profile()),
        session: session);
    final tile = find.byKey(const Key('account_delete_tile'));
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await _settle(tester);
    final confirm = find.byKey(const Key('account_delete_confirm'));
    final phrase = find.byKey(const Key('account_delete_phrase'));
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    await tester.enterText(phrase, 'DELETE');
    await tester.pump();
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    await tester.enterText(phrase, 'DELETE ACCOUNT');
    await tester.pump();
    expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);
    await tester.tap(find.text('Cancel'));
    await _settle(tester);
    expect(confirm, findsNothing);
  });

  testWidgets('shows the profile loaded from GetProfile', (tester) async {
    await _pumpAccount(tester, _FakeProfileCubit(profile: _profile()));

    expect(find.text('Luqma User'), findsOneWidget);
    expect(find.text(_email), findsWidgets,
        reason: 'the hero and the email card both show the account address');
    await _openOverview(tester);
    expect(find.text('+20349378080'), findsOneWidget);
    expect(find.text('1 Probe Street'), findsOneWidget);
    expect(find.text('Verified'), findsOneWidget);
    expect(find.text('Not verified'), findsOneWidget);
    expect(find.text('Member since'), findsOneWidget);
    expect(find.text('2026-11-28'), findsOneWidget);
  });

  testWidgets('shows a not-verified badge instead of claiming confirmation',
      (tester) async {
    await _pumpAccount(
      tester,
      _FakeProfileCubit(
          profile:
              _profile(emailConfirmed: false, phoneNumberConfirmed: false)),
    );

    await _openOverview(tester);
    expect(find.text('Not verified'), findsNWidgets(2));
    expect(find.text('Verified'), findsNothing);
  });

  testWidgets('shows verified phone and unverified email', (tester) async {
    await _pumpAccount(
      tester,
      _FakeProfileCubit(
          profile:
              _profile(emailConfirmed: false, phoneNumberConfirmed: true)),
    );

    await _openOverview(tester);
    expect(find.text('Verified'), findsOneWidget);
    expect(find.text('Not verified'), findsOneWidget);
  });

  testWidgets('shows both email and phone as verified', (tester) async {
    await _pumpAccount(
      tester,
      _FakeProfileCubit(
          profile: _profile(emailConfirmed: true, phoneNumberConfirmed: true)),
    );

    await _openOverview(tester);
    expect(find.text('Verified'), findsNWidgets(2));
    expect(find.text('Not verified'), findsNothing);
  });

  testWidgets('shows a loading state before the profile arrives',
      (tester) async {
    await _pumpAccount(tester, _FakeProfileCubit());

    await _openOverview(tester);
    expect(find.text('Loading your profile'), findsOneWidget);
  });

  testWidgets('shows a retryable error when the profile fails to load',
      (tester) async {
    // Arm the failure before the page's first load runs.
    final cubit = _FakeProfileCubit(profile: _profile());
    cubit.failNextLoad();
    await _pumpAccount(tester, cubit);

    await _openOverview(tester);
    expect(
      find.textContaining('Your profile could not be loaded'),
      findsOneWidget,
    );

    // A retry that succeeds replaces the error with the profile.
    cubit.load();
    await _settle(tester);
    expect(
        find.textContaining('Your profile could not be loaded'), findsNothing);
    expect(find.text('Luqma User'), findsOneWidget);
  });

  testWidgets('retry button re-requests the profile', (tester) async {
    final cubit = _FakeProfileCubit(profile: _profile());
    cubit.failNextLoad();
    await _pumpAccount(tester, cubit);

    await _openOverview(tester);
    cubit.loadCalls = 0;
    final retry = find.text('Retry');
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await _settle(tester);

    expect(cubit.loadCalls, 1);
    expect(find.text('Luqma User'), findsOneWidget);
  });

  testWidgets('edit profile action opens the edit route', (tester) async {
    await _pumpAccount(tester, _FakeProfileCubit(profile: _profile()));

    await _tapTile(tester, 'account_edit_profile_tile');
    await _settle(tester);

    expect(find.text('edit-profile-stub'), findsOneWidget);
  });

  testWidgets('change password action opens the in-app reset route',
      (tester) async {
    await _pumpAccount(tester, _FakeProfileCubit(profile: _profile()));

    await _tapTile(tester, 'account_change_password_tile');
    await _settle(tester);

    expect(find.text('change-password-stub'), findsOneWidget);
  });

  testWidgets('adopts the profile the edit screen pops back', (tester) async {
    final cubit = _FakeProfileCubit(profile: _profile());
    await _pumpAccount(tester, cubit);

    await _tapTile(tester, 'account_edit_profile_tile');
    await _settle(tester);
    expect(find.text('edit-profile-stub'), findsOneWidget);

    // The stub stands in for EditProfilePage: it pops the record the server
    // actually stored, which is what the real page does after a save.
    await tester.tap(find.text('pop-edit-result'));
    await _settle(tester);

    expect(cubit.adopted, isNotNull);
    expect(cubit.adopted!.email, _email);
    // The tab keeps showing the account once the edit route is gone.
    expect(find.byType(AccountPage), findsOneWidget);
    expect(find.text('Luqma User'), findsOneWidget);
  });

  testWidgets('renders without a profile cubit in the tree', (tester) async {
    // A widget test that pumps the page on its own must not crash: the tab
    // degrades to placeholders instead.
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: const Scaffold(body: AccountPage()),
      ),
    );
    await _settle(tester);

    expect(find.byType(AccountPage), findsOneWidget);
    await _openOverview(tester);
    expect(find.text('Currently unavailable'), findsWidgets);
    expect(find.text('Loading your profile'), findsNothing);
  });

  testWidgets('keeps working in Arabic and dark mode', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final preferences = PreferencesStorageService(
      await SharedPreferences.getInstance(),
    );

    await tester.pumpWidget(
      BlocProvider<ProfileCubit>.value(
        value: _FakeProfileCubit(profile: _profile()),
        child: BlocProvider<AppSettingsCubit>(
          create: (_) =>
              AppSettingsCubit(preferencesStorageService: preferences),
          child: MaterialApp(
            theme: AppTheme.dark,
            locale: const Locale('ar'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(body: AccountPage()),
            ),
          ),
        ),
      ),
    );
    await _settle(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('حسابي'), findsOneWidget);
    expect(find.text(_email), findsWidgets);
  });

  for (final locale in [const Locale('en'), const Locale('ar')]) {
    testWidgets('long email and phone do not overflow ($locale)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const longEmail =
          'very.long.customer.email.address.that.should.not.overflow@example-domain.test';
      final profile = UserProfile(
        id: 'id',
        name: 'A very long customer display name that should still fit',
        email: longEmail,
        phoneNumber: '+20122936195099999999',
        address: '1 Probe Street, very long address line that wraps',
        role: 'User',
        emailConfirmed: true,
        phoneNumberConfirmed: false,
        isArchived: false,
        createdAt: DateTime.utc(2026, 11, 28),
      );
      await tester.pumpWidget(
        BlocProvider<ProfileCubit>.value(
          value: _FakeProfileCubit(profile: profile),
          child: MaterialApp(
            theme: AppTheme.light,
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: Directionality(
              textDirection: locale.languageCode == 'ar'
                  ? TextDirection.rtl
                  : TextDirection.ltr,
              child: const Scaffold(body: AccountPage()),
            ),
          ),
        ),
      );
      await _settle(tester);
      final overview = find.widgetWithText(
        ExpansionTile,
        AppLocalizations(locale).account.overview,
      );
      await tester.ensureVisible(overview);
      // Duration.zero scroll does not layout until the next frame. Tapping
      // immediately misses a tile that started below a short surface.
      await _settle(tester);
      await tester.tap(overview);
      await _settle(tester);

      expect(find.text(longEmail), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }
}

Future<void> _openOverview(WidgetTester tester) async {
  final overview = find.widgetWithText(
    ExpansionTile,
    AppLocalizations(const Locale('en')).account.overview,
  );
  await tester.ensureVisible(overview);
  await _settle(tester);
  await tester.tap(overview);
  await _settle(tester);
}

Future<void> _tapTile(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await _settle(tester);
  await tester.tap(find.byKey(Key(key)));
}

/// Bounded settle: the profile loading state animates a progress indicator
/// forever, so `pumpAndSettle` would time out.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
}

Future<void> _pumpAccount(
  WidgetTester tester,
  ProfileCubit profileCubit, {
  AuthSessionCubit? session,
}) async {
  await tester.binding.setSurfaceSize(const Size(800, 2000));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  final settings = AppSettingsCubit(
    preferencesStorageService:
        PreferencesStorageService(await SharedPreferences.getInstance()),
  );
  addTearDown(settings.close);
  addTearDown(profileCubit.close);

  await tester.pumpWidget(
    MultiBlocProvider(
      providers: <BlocProvider<dynamic>>[
        BlocProvider<ProfileCubit>.value(value: profileCubit),
        if (session != null)
          BlocProvider<AuthSessionCubit>.value(value: session),
        BlocProvider<AppSettingsCubit>.value(value: settings),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        onGenerateRoute: (settings) {
          if (settings.name == AppRoutes.editProfile) {
            return MaterialPageRoute<UserProfile?>(
              settings: settings,
              builder: (context) => Scaffold(
                body: Column(
                  children: <Widget>[
                    const Text('edit-profile-stub'),
                    ElevatedButton(
                      onPressed: () =>
                          Navigator.of(context).pop<UserProfile?>(_profile()),
                      child: const Text('pop-edit-result'),
                    ),
                  ],
                ),
              ),
            );
          }
          if (settings.name == AppRoutes.changePassword) {
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) =>
                  const Scaffold(body: Text('change-password-stub')),
            );
          }
          return null;
        },
        home: const Scaffold(body: AccountPage()),
      ),
    ),
  );
  await _settle(tester);
}

class _UnusedAccountDeletionRepository extends Fake
    implements AccountDeletionRepository {}

/// A cubit that behaves like the real one for the states the page renders,
/// without any Dio call.
class _FakeProfileCubit extends Cubit<ProfileState> implements ProfileCubit {
  _FakeProfileCubit({UserProfile? profile})
      : _profile = profile,
        super(const ProfileState.initial());

  UserProfile? _profile;
  bool _failNext = false;
  int loadCalls = 0;
  UserProfile? adopted;

  @override
  Future<void> load() async {
    loadCalls++;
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
  void showProfile(UserProfile profile) {
    _profile = profile;
    adopted = profile;
    emit(state.copyWith(
      status: ProfileStatus.ready,
      profile: profile,
      clearFailure: true,
    ));
  }

  @override
  Future<void> update(ProfileDraft draft) async {}

  @override
  void clearSaveFailure() {}

  @override
  void reset() {}
}
