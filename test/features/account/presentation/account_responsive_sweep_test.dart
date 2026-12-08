import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/di/service_locator.dart';
import 'package:luqma_app/core/presentation/cubit/app_settings_cubit.dart';
import 'package:luqma_app/core/storage/preferences_storage_service.dart';
import 'package:luqma_app/core/storage/secure_storage_service.dart';
import 'package:luqma_app/features/account/domain/entities/profile_draft.dart';
import 'package:luqma_app/features/account/domain/entities/user_profile.dart';
import 'package:luqma_app/features/account/domain/repositories/account_deletion_repository.dart';
import 'package:luqma_app/features/account/presentation/cubit/profile_cubit.dart';
import 'package:luqma_app/features/account/presentation/cubit/profile_state.dart';
import 'package:luqma_app/features/account/presentation/pages/account_page.dart';
import 'package:luqma_app/features/account/presentation/pages/change_password_page.dart';
import 'package:luqma_app/features/account/presentation/pages/edit_profile_page.dart';
import 'package:luqma_app/features/authentication/password_reset/presentation/cubit/password_reset_cubit.dart';
import 'package:luqma_app/features/authentication/password_reset/presentation/cubit/password_reset_state.dart';
import 'package:luqma_app/features/authentication/presentation/cubit/auth_session_cubit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../cart/support/responsive_sweep.dart';

final _profile = UserProfile(
  id: 'id',
  name: 'Mohamed Abdelrahman Elsayed Mahmoud',
  email: 'a.very.long.email.address.for.testing@example-domain.test',
  phoneNumber: '+201000000000',
  address: '12 Very Long Street Name, Apartment 45, Nasr City, Cairo',
  role: 'User',
  emailConfirmed: false,
  isArchived: false,
  createdAt: DateTime.utc(2026, 11, 28),
);

class _Profile extends Cubit<ProfileState> implements ProfileCubit {
  _Profile()
      : super(ProfileState(status: ProfileStatus.ready, profile: _profile));
  @override
  Future<void> load() async {}
  @override
  void showProfile(UserProfile profile) {}
  @override
  Future<void> update(ProfileDraft draft) async {}
  @override
  void clearSaveFailure() {}
  @override
  void reset() {}
}

class _Reset extends Cubit<PasswordResetState> implements PasswordResetCubit {
  _Reset() : super(const PasswordResetState.initial());
  @override
  bool get canRequest => true;
  @override
  int get requestCooldownRemaining => 0;
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _Deletion extends Fake implements AccountDeletionRepository {}

void main() {
  setUpAll(() => sl.registerSingleton<AccountDeletionRepository>(_Deletion()));
  tearDownAll(() => sl.unregister<AccountDeletionRepository>());

  Future<void> pump(
      WidgetTester tester, Locale locale, double scale, Widget home) async {
    SharedPreferences.setMockInitialValues({});
    final settings = AppSettingsCubit(
        preferencesStorageService:
            PreferencesStorageService(await SharedPreferences.getInstance()));
    final session = AuthSessionCubit(
        secureStorageService:
            SecureStorageService(const FlutterSecureStorage()),
        accountDeletion: _Deletion());
    final profile = _Profile();
    final reset = _Reset();
    addTearDown(settings.close);
    addTearDown(session.close);
    addTearDown(profile.close);
    addTearDown(reset.close);
    await tester.pumpWidget(sweepApp(
      locale: locale,
      scale: scale,
      home: home,
      wrap: (app) => MultiBlocProvider(providers: [
        BlocProvider<AppSettingsCubit>.value(value: settings),
        BlocProvider<AuthSessionCubit>.value(value: session),
        BlocProvider<ProfileCubit>.value(value: profile),
        BlocProvider<PasswordResetCubit>.value(value: reset),
      ], child: app),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  responsiveSweep('account page', (tester, locale, scale) async {
    await pump(tester, locale, scale, const Scaffold(body: AccountPage()));
    await tester.scrollUntilVisible(
        find.byKey(const Key('account_logout_tile')), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
  });

  responsiveSweep('account delete dialog', (tester, locale, scale) async {
    await pump(tester, locale, scale, const Scaffold(body: AccountPage()));
    final tile = find.byKey(const Key('account_delete_tile'));
    await tester.scrollUntilVisible(tile, 300,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final confirm = find.byKey(const Key('account_delete_confirm'));
    await tester.ensureVisible(confirm);
    await tester.pump(const Duration(milliseconds: 400));
    expect(confirm.hitTestable(), findsOneWidget);
  });

  responsiveSweep('edit profile', (tester, locale, scale) async {
    await pump(tester, locale, scale, const EditProfilePage());
    await tester.ensureVisible(find.byKey(const Key('edit-profile-submit')));
    await tester.pumpAndSettle();
  });

  responsiveSweep('change password', (tester, locale, scale) async {
    await pump(tester, locale, scale, const ChangePasswordPage());
    await tester.ensureVisible(find.byKey(const Key('change-password-submit')));
    await tester.pumpAndSettle();
  });
}
