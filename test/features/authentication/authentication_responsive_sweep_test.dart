import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/features/authentication/email_verification/domain/entities/email_verification_result.dart';
import 'package:luqma_app/features/authentication/email_verification/domain/repositories/email_verification_repository.dart';
import 'package:luqma_app/features/authentication/email_verification/domain/usecases/confirm_email_use_case.dart';
import 'package:luqma_app/features/authentication/email_verification/domain/usecases/resend_otp_use_case.dart';
import 'package:luqma_app/features/authentication/email_verification/presentation/cubit/email_verification_cubit.dart';
import 'package:luqma_app/features/authentication/email_verification/presentation/pages/email_verification_page.dart';
import 'package:luqma_app/features/authentication/login/domain/entities/auth_session.dart';
import 'package:luqma_app/features/authentication/login/domain/repositories/login_repository.dart';
import 'package:luqma_app/features/authentication/login/domain/usecases/login_use_case.dart';
import 'package:luqma_app/features/authentication/login/presentation/cubit/login_cubit.dart';
import 'package:luqma_app/features/authentication/login/presentation/pages/login_page.dart';
import 'package:luqma_app/features/authentication/password_reset/domain/entities/password_reset_result.dart';
import 'package:luqma_app/features/authentication/password_reset/domain/repositories/password_reset_repository.dart';
import 'package:luqma_app/features/authentication/password_reset/domain/usecases/forgot_password_use_case.dart';
import 'package:luqma_app/features/authentication/password_reset/domain/usecases/reset_password_use_case.dart';
import 'package:luqma_app/features/authentication/password_reset/presentation/cubit/password_reset_cubit.dart';
import 'package:luqma_app/features/authentication/password_reset/presentation/pages/forgot_password_page.dart';
import 'package:luqma_app/features/authentication/password_reset/presentation/pages/reset_password_page.dart';
import 'package:luqma_app/features/authentication/register/domain/entities/register_result.dart';
import 'package:luqma_app/features/authentication/register/domain/repositories/register_repository.dart';
import 'package:luqma_app/features/authentication/register/domain/usecases/register_use_case.dart';
import 'package:luqma_app/features/authentication/register/presentation/cubit/register_cubit.dart';
import 'package:luqma_app/features/authentication/register/presentation/pages/register_page.dart';

import '../../support/responsive_sweep.dart';

const _email = 'a.very.long.customer.address@example-domain.test';

void main() {
  responsiveSweep('login', (tester, locale, scale) async {
    await tester.pumpWidget(sweepApp(
      locale: locale,
      scale: scale,
      home: BlocProvider<LoginCubit>(
        create: (_) => LoginCubit(loginUseCase: LoginUseCase(_Login())),
        child: const LoginPage(),
      ),
    ));
    await tester.pumpAndSettle();
  });

  responsiveSweep('register', (tester, locale, scale) async {
    await tester.pumpWidget(sweepApp(
      locale: locale,
      scale: scale,
      home: BlocProvider<RegisterCubit>(
        create: (_) =>
            RegisterCubit(registerUseCase: RegisterUseCase(_Register())),
        child: const RegisterPage(),
      ),
    ));
    await tester.pumpAndSettle();
  });

  Future<void> pumpReset(
      WidgetTester tester, Locale locale, double scale, Widget page) async {
    final cubit = PasswordResetCubit(
      forgotPasswordUseCase: ForgotPasswordUseCase(_Reset()),
      resetPasswordUseCase: ResetPasswordUseCase(_Reset()),
    );
    addTearDown(cubit.close);
    await tester.pumpWidget(sweepApp(
      locale: locale,
      scale: scale,
      home: BlocProvider<PasswordResetCubit>.value(value: cubit, child: page),
    ));
    await tester.pumpAndSettle();
  }

  responsiveSweep('forgot password', (tester, locale, scale) async {
    await pumpReset(
        tester, locale, scale, const ForgotPasswordPage(email: _email));
  });

  responsiveSweep('reset password', (tester, locale, scale) async {
    await pumpReset(
        tester, locale, scale, const ResetPasswordPage(email: _email));
  });

  responsiveSweep('email verification', (tester, locale, scale) async {
    await tester.pumpWidget(sweepApp(
      locale: locale,
      scale: scale,
      home: BlocProvider<EmailVerificationCubit>(
        create: (_) => EmailVerificationCubit(
          confirmEmailUseCase: ConfirmEmailUseCase(_Verify()),
          resendOtpUseCase: ResendOtpUseCase(_Verify()),
        ),
        child: const EmailVerificationPage(email: _email),
      ),
    ));
    await tester.pumpAndSettle();
  });

  for (final locale in sweepLocales) {
    for (final registering in [false, true]) {
      testWidgets('email form with keyboard $locale registering=$registering',
          (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final copy = AppLocalizations(locale).auth;
        await tester.pumpWidget(sweepApp(
          locale: locale,
          scale: 2,
          home: registering
              ? BlocProvider<RegisterCubit>(
                  create: (_) => RegisterCubit(
                      registerUseCase: RegisterUseCase(_Register())),
                  child: const RegisterPage(),
                )
              : BlocProvider<LoginCubit>(
                  create: (_) =>
                      LoginCubit(loginUseCase: LoginUseCase(_Login())),
                  child: const LoginPage(),
                ),
        ));
        await tester.pumpAndSettle();
        for (final label in [
          copy.continueWith,
          copy.apple,
          copy.appleLogin,
          copy.facebook,
          copy.facebookLogin,
          copy.google,
          copy.googleLogin,
        ]) {
          expect(find.text(label), findsNothing);
          expect(find.byTooltip(label), findsNothing);
        }

        final email = find.widgetWithText(TextFormField, copy.email);
        await tester.ensureVisible(email);
        await tester.enterText(email, _email);
        tester.view.viewInsets = const FakeViewPadding(bottom: 280);
        await tester.pumpAndSettle();
        final submit = find.widgetWithText(
            ElevatedButton, registering ? copy.createAccount : copy.login);
        await tester.ensureVisible(submit);
        await tester.pumpAndSettle();

        expect(submit.hitTestable(), findsOneWidget);
        expect(tester.getBottomRight(submit).dy, lessThanOrEqualTo(360));
        expect(tester.takeException(), isNull);
      });
    }
  }
}

class _Login implements LoginRepository {
  @override
  Future<AuthSession> login({
    required String email,
    required String password,
  }) async =>
      AuthSession(
        userId: '1',
        userName: 'user',
        role: 'Customer',
        token: 'token',
        expiresAt: DateTime(2100),
      );
}

class _Register implements RegisterRepository {
  @override
  Future<RegisterResult> register({
    required String userName,
    required String email,
    required String password,
    required String confirmPassword,
    required String phoneNumber,
    required String address,
  }) async =>
      const RegisterResult(message: 'ok');
}

class _Reset implements PasswordResetRepository {
  @override
  Future<PasswordResetResult> forgotPassword({required String email}) async =>
      const PasswordResetResult(message: 'ok');

  @override
  Future<PasswordResetResult> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) async =>
      const PasswordResetResult(message: 'ok');
}

class _Verify implements EmailVerificationRepository {
  @override
  Future<EmailVerificationResult> confirmEmail({
    required String email,
    required String otp,
  }) async =>
      const EmailVerificationResult(message: 'ok');

  @override
  Future<EmailVerificationResult> resendOtp({required String email}) async =>
      const EmailVerificationResult(message: 'ok');
}
