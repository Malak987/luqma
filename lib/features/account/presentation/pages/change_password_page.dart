import 'dart:async';

import 'package:flutter/material.dart';
import '../../../../core/theme/app_sizes.dart';
import '../../../../core/widgets/app_content_width.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/localization/validation_messages.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../authentication/password_reset/presentation/cubit/password_reset_cubit.dart';
import '../../../authentication/password_reset/presentation/cubit/password_reset_state.dart';
import '../../../authentication/shared/widgets/auth_password_field.dart';
import '../../../authentication/shared/widgets/password_requirements.dart';
import '../cubit/profile_cubit.dart';
import '../cubit/profile_state.dart';

/// Identifies the actions so tests can target them without matching composed,
/// localized button copy.
@visibleForTesting
const Key kChangePasswordSubmitKey = Key('change-password-submit');
@visibleForTesting
const Key kChangePasswordResendKey = Key('change-password-resend');

/// In-app password reset, entered from the authenticated Profile tab.
///
/// The decisive difference from the unauthenticated Forgot Password flow is
/// **where the email comes from**:
///
/// * here it is read from `GET /api/Account/GetProfile` for the account that
///   owns the stored token, and there is deliberately **no email field** —
///   nothing the user types can change which account is reset;
/// * on the Forgot Password screen the user types the address themselves.
///
/// Both flows share [PasswordResetCubit], its use cases and the same two
/// endpoints (`ForgotPassword` for the code, `ResetPassword` to consume it), so
/// the business logic is not duplicated — only the source of the address
/// differs.
class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({super.key});

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _otpController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  final _otpFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();
  final _confirmPasswordFocusNode = FocusNode();

  /// Mirrors `PasswordResetCubit.requestCooldownRemaining` so the countdown
  /// label repaints without the cubit emitting a state every second.
  late int _cooldownRemaining;
  Timer? _cooldownTicker;

  /// Guards the automatic code request: one per visit to this page, and never
  /// re-armed by a rebuild.
  bool _otpRequested = false;

  /// The address a code was actually sent to, taken from the cubit after a
  /// successful `ForgotPassword` call.
  String? _codeSentTo;

  @override
  void initState() {
    super.initState();
    final resetCubit = context.read<PasswordResetCubit>();
    _cooldownRemaining = resetCubit.requestCooldownRemaining;
    _startCooldownTicker();
    // The profile is always re-read here rather than trusting a screen that
    // may have been open for a while: this address decides which account gets
    // its password changed.
    context.read<ProfileCubit>().load();
  }

  @override
  void dispose() {
    _cooldownTicker?.cancel();
    _otpController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    _otpFocusNode.dispose();
    _passwordFocusNode.dispose();
    _confirmPasswordFocusNode.dispose();
    super.dispose();
  }

  void _startCooldownTicker() {
    _cooldownTicker?.cancel();
    _cooldownTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) {
        _cooldownTicker?.cancel();
        return;
      }
      final remaining =
          context.read<PasswordResetCubit>().requestCooldownRemaining;
      if (remaining != _cooldownRemaining) {
        setState(() => _cooldownRemaining = remaining);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    final copy = l10n.account;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Text(copy.changePasswordTitle),
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
      ),
      body: AppContentWidth(
        maxWidth: AppSizes.formContentMaxWidth,
        child: SafeArea(
          child: BlocListener<ProfileCubit, ProfileState>(
            listenWhen: (previous, current) =>
                previous.profile?.email != current.profile?.email ||
                previous.status != current.status,
            listener: (context, state) => _onProfileChanged(state),
            child: BlocListener<PasswordResetCubit, PasswordResetState>(
              listenWhen: (previous, current) =>
                  previous.status != current.status ||
                  previous.failedAction != current.failedAction ||
                  previous.isResending != current.isResending ||
                  previous.email != current.email,
              listener: (context, state) =>
                  _onResetStateChanged(context, l10n, state),
              child: BlocBuilder<ProfileCubit, ProfileState>(
                builder: (context, profileState) {
                  final email = profileState.email;

                  if (profileState.hasLoadFailure) {
                    return RefreshIndicator(
                      onRefresh: () => context.read<ProfileCubit>().load(),
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          SizedBox(
                            height: MediaQuery.sizeOf(context).height * 0.6,
                            child: _CenteredFeedback(
                              icon: Icons.cloud_off_outlined,
                              message: copy.profileLoadFailed,
                              action: AppButton(
                                key: const Key('change-password-retry-profile'),
                                text: copy.retry,
                                onPressed: context.read<ProfileCubit>().load,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  if (email == null) {
                    // No address on file: never substitute one, and offer a way
                    // forward instead of a dead end.
                    return RefreshIndicator(
                      onRefresh: () => context.read<ProfileCubit>().load(),
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          SizedBox(
                            height: MediaQuery.sizeOf(context).height * 0.6,
                            child: _CenteredFeedback(
                              icon: Icons.alternate_email,
                              message: profileState.profile == null
                                  ? copy.profileLoading
                                  : copy.profileEmailMissing,
                              loading: profileState.profile == null,
                              action: profileState.profile == null
                                  ? null
                                  : Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        AppButton(
                                          key: const Key(
                                              'change-password-retry-email'),
                                          text: copy.retry,
                                          onPressed:
                                              context.read<ProfileCubit>().load,
                                        ),
                                        const SizedBox(height: AppSpacing.sm),
                                        TextButton(
                                          key: const Key(
                                              'change-password-sign-in-recovery'),
                                          onPressed: _openSignInRecovery,
                                          child: Text(copy.useSignInRecovery),
                                        ),
                                        const SizedBox(height: AppSpacing.sm),
                                        Text(
                                          copy.profileEmailMissingHelp,
                                          textAlign: TextAlign.center,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                  color: colors.mutedText),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  return _buildForm(context, l10n, email);
                },
              ),
            ),
          ),
        )
      ),
    );
  }

  Widget _buildForm(
    BuildContext context,
    AppLocalizations l10n,
    String email,
  ) {
    final copy = l10n.account;
    return RefreshIndicator(
      onRefresh: () => context.read<ProfileCubit>().load(),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Form(
          key: _formKey,
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _PasswordIntro(text: copy.changePasswordIntro),
            const SizedBox(height: AppSpacing.md),
            // Read-only context: the address the code went to. There is no
            // email field on this screen, by design.
            _ReadOnlyEmail(
              label: copy.resetCodeSentTo,
              email: email,
              statusLabel: _codeSentTo == email
                  ? copy.resetCodeDelivered
                  : copy.sendingResetCode,
            ),
            const SizedBox(height: AppSpacing.lg),
            AppTextField(
              controller: _otpController,
              hintText: l10n.auth.resetOtp,
              semanticLabel: l10n.auth.resetOtpLabel,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.next,
              textAlign: TextAlign.center,
              focusNode: _otpFocusNode,
              maxLength: Validators.otpLength,
              validator: (value) =>
                  l10n.validationMessage(Validators.otp(value)),
              onSubmitted: (_) => _passwordFocusNode.requestFocus(),
            ),
            const SizedBox(height: AppSpacing.md),
            _PasswordFieldsCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AuthPasswordField(
                    controller: _newPasswordController,
                    hintText: l10n.auth.newPassword,
                    focusNode: _passwordFocusNode,
                    textInputAction: TextInputAction.next,
                    validator: (value) =>
                        l10n.validationMessage(Validators.strongPassword(value)),
                    onSubmitted: (_) => _confirmPasswordFocusNode.requestFocus(),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  PasswordRequirements(controller: _newPasswordController),
                  const SizedBox(height: AppSpacing.md),
                  AuthPasswordField(
                    controller: _confirmPasswordController,
                    hintText: l10n.auth.confirmNewPassword,
                    focusNode: _confirmPasswordFocusNode,
                    textInputAction: TextInputAction.done,
                    validator: (value) => l10n.validationMessage(
                      Validators.confirmPassword(
                        value,
                        _newPasswordController.text,
                      ),
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            BlocSelector<PasswordResetCubit, PasswordResetState, bool>(
              selector: (state) => state.isResetting,
              builder: (context, isResetting) => AppButton(
                key: kChangePasswordSubmitKey,
                text: copy.resetPasswordAction,
                width: double.infinity,
                loading: isResetting,
                enabled: !isResetting,
                semanticLabel: copy.resetPasswordAction,
                onPressed: _submit,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            // Rebuilt with the page rather than by a selector: the countdown
            // text comes from `_cooldownRemaining`, which the ticker updates
            // with `setState`.
            BlocBuilder<PasswordResetCubit, PasswordResetState>(
              builder: (context, state) {
                final isResending = state.isResending;
                final coolingDown = _cooldownRemaining > 0;
                return AppButton(
                  key: kChangePasswordResendKey,
                  text: coolingDown
                      ? l10n.auth.resendIn(_cooldownRemaining)
                      : copy.resendResetCode,
                  width: double.infinity,
                  loading: isResending,
                  enabled: !isResending && !coolingDown,
                  semanticLabel: copy.resendResetCode,
                  onPressed: () => _resend(email),
                );
              },
            ),
            SizedBox(height: MediaQuery.paddingOf(context).bottom),
          ],
        ),
      ),
      ),
    );
  }

  /// Starts the OTP request as soon as the profile supplies the address.
  ///
  /// The cubit is the guard: it refuses while anything is in flight and during
  /// the cooldown, so this can never fire twice for one visit.
  void _onProfileChanged(ProfileState state) {
    final email = state.email;
    if (email == null || _otpRequested) {
      return;
    }
    _otpRequested = true;
    context.read<PasswordResetCubit>().requestReset(email: email);
  }

  void _onResetStateChanged(
    BuildContext context,
    AppLocalizations l10n,
    PasswordResetState state,
  ) {
    if (state.hasFailure) {
      final failed = state.failedAction;
      if (failed == PasswordResetAction.request ||
          failed == PasswordResetAction.resend) {
        _showMessage(context, l10n.account.resetCodeSendFailed);
      } else {
        _showMessage(context, l10n.account.resetPasswordFailed);
      }
      return;
    }

    if (state.isBusy) {
      return;
    }

    // A code is only ever requested for the profile address, so this is the
    // confirmation that a code really went to the account being changed.
    final email = state.email;
    if (email != null && email.isNotEmpty) {
      if (_codeSentTo != email) {
        setState(() => _codeSentTo = email);
      }
    }

    if (state.isResetDone) {
      _showMessage(context, state.message ?? l10n.account.resetPasswordSuccess);
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    }
    // The session is deliberately left untouched here. `ResetPassword` answers
    // `{"data": ""}` and returns no token, and nothing in the documented
    // contract says whether the existing token survives a password change, so
    // neither logging the user out nor claiming they are still signed in would
    // be supported by evidence. If the token has been invalidated server-side,
    // the next authenticated call answers 401 and the session is cleared then.
  }

  void _submit() {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final cubit = context.read<ProfileCubit>();
    // The address is re-read from the loaded profile at submit time rather
    // than from anything the user could have influenced.
    final email = cubit.state.email;
    if (email == null) {
      _showMessage(
        context,
        AppLocalizations.of(context).account.profileEmailMissing,
      );
      return;
    }

    context.read<PasswordResetCubit>().resetPassword(
          email: email,
          otp: _otpController.text,
          newPassword: _newPasswordController.text,
        );
  }

  /// There is no dedicated resend endpoint, so this re-requests the code
  /// through the same `ForgotPassword` call, still with the profile address.
  void _resend(String email) {
    final cubit = context.read<PasswordResetCubit>();
    if (!cubit.canRequest) {
      return;
    }
    cubit.resendCode(email: email);
  }

  /// Safe recovery path when the profile carries no address: fall back to the
  /// unauthenticated Forgot Password screen, where the user types it.
  void _openSignInRecovery() {
    AppRouter.pushNamed<void>(context, AppRoutes.forgotPassword);
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }


}

/// Shows the account address as read-only context. It is intentionally not a
/// form field: the user must not be able to point the reset at another account.
class _ReadOnlyEmail extends StatelessWidget {
  const _ReadOnlyEmail({
    required this.label,
    required this.email,
    required this.statusLabel,
  });

  final String label;
  final String email;
  final String statusLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.mail_outline, size: 18, color: colors.mutedText),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: colors.mutedText),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            email,
            key: const Key('change-password-email'),
            style: theme.textTheme.titleSmall
                ?.copyWith(color: colors.headingText, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: <Widget>[
              Icon(
                Icons.mark_email_read_outlined,
                size: 14,
                color: colors.mutedText,
              ),
              const SizedBox(width: AppSpacing.xxs),
              Expanded(
                child: Text(
                  statusLabel,
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: colors.mutedText),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CenteredFeedback extends StatelessWidget {
  const _CenteredFeedback({
    required this.icon,
    required this.message,
    this.action,
    this.loading = false,
  });

  final IconData icon;
  final String message;
  final Widget? action;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (loading)
              CircularProgressIndicator(color: colors.primary)
            else
              Icon(icon, size: 40, color: colors.mutedText),
            const SizedBox(height: AppSpacing.md),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            if (action != null) ...<Widget>[
              const SizedBox(height: AppSpacing.lg),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

class _PasswordIntro extends StatelessWidget {
  const _PasswordIntro({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(children: [
        Icon(Icons.lock_outline_rounded, color: colors.onPrimaryContainer),
        const SizedBox(width: AppSpacing.md),
        Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyLarge
            ?.copyWith(color: colors.onPrimaryContainer))),
      ]),
    );
  }
}

class _PasswordFieldsCard extends StatelessWidget {
  const _PasswordFieldsCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.border),
      ),
      child: child,
    );
  }
}
