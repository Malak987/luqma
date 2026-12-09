import 'package:flutter/material.dart';
import '../../../../core/theme/app_sizes.dart';
import '../../../../core/widgets/app_content_width.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/localization/validation_messages.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../domain/entities/profile_draft.dart';
import '../../domain/entities/user_profile.dart';
import '../cubit/profile_cubit.dart';
import '../cubit/profile_state.dart';

/// Identifies the submit action so tests can target it without matching
/// composed, localized button copy.
@visibleForTesting
const Key kEditProfileSubmitKey = Key('edit-profile-submit');

/// Edit mode for the fields `PUT /api/Account/UpdateProfile` accepts.
///
/// Server-managed values — `id`, `role`, `emailConfirmed`, `isArchived`,
/// `createAt`, `updateAt` — are deliberately absent: the request model has no
/// way to express them, and the confirmation status is shown read-only.
///
/// `email` is sent on every save, because the endpoint clears any of the four
/// keys it is not given, but it is **not editable**: the backend has been
/// verified live to discard a changed address while still answering success, so
/// the row shows the account's own address read-only instead of inviting an
/// edit that could never take effect.
///
/// On a successful save the page pops the **authoritative** record the server
/// returned, not the draft the user typed, so the caller never displays a value
/// the backend did not store.
class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();

  /// Holds the account address so it can be displayed and sent, never edited.
  ///
  /// `PUT /api/Account/UpdateProfile` accepts an `email` key but has been
  /// verified live to discard a changed one while still answering success. The
  /// row is therefore read-only: the address the user sees is the address that
  /// gets sent, so the screen cannot promise a change it cannot make.
  final _emailController = TextEditingController();

  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();

  final _nameFocusNode = FocusNode();
  final _phoneFocusNode = FocusNode();
  final _addressFocusNode = FocusNode();

  /// The profile the form was seeded from.
  UserProfile? _seeded;

  /// Forces the next ready profile to reseed the form (used by pull-to-refresh).
  bool _forceReseed = false;

  @override
  void initState() {
    super.initState();
    final cubit = context.read<ProfileCubit>();
    final profile = cubit.state.profile;
    if (profile != null) {
      _seed(profile);
    } else {
      cubit.load();
    }
  }

  void _seed(UserProfile profile) {
    _seeded = profile;
    _emailController.text = profile.email;
    _nameController.text = profile.name;
    _phoneController.text = profile.phoneNumber;
    _addressController.text = profile.address;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _nameFocusNode.dispose();
    _phoneFocusNode.dispose();
    _addressFocusNode.dispose();
    super.dispose();
  }

  ProfileDraft get _draft => ProfileDraft(
        userName: _nameController.text,
        // Always the profile's own address. The endpoint clears any of the four
        // keys it is not given, so the value still has to be sent even though
        // the row is read-only and cannot be changed.
        email: _emailController.text,
        phoneNumber: _phoneController.text,
        address: _addressController.text,
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;

    return BlocListener<ProfileCubit, ProfileState>(
      listenWhen: (previous, current) =>
          _submitted && previous.isSaving && !current.isSaving,
      listener: (context, state) => _onStateChanged(context, l10n, state),
      child: Scaffold(
        backgroundColor: colors.background,
        appBar: AppBar(
          title: Text(l10n.account.editProfile),
          backgroundColor: colors.primary,
          foregroundColor: colors.onPrimary,
        ),
        body: AppContentWidth(
          maxWidth: AppSizes.formContentMaxWidth,
          child: SafeArea(
            child: BlocBuilder<ProfileCubit, ProfileState>(
              builder: (context, state) {
                final copy = l10n.account;
                if (state.hasLoadFailure) {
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
                              text: copy.retry,
                              onPressed: context.read<ProfileCubit>().load,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }

                final profile = state.profile;
                if (profile == null) {
                  return RefreshIndicator(
                    onRefresh: () => context.read<ProfileCubit>().load(),
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(
                          height: MediaQuery.sizeOf(context).height * 0.6,
                          child: _CenteredFeedback(
                            icon: Icons.person_outline,
                            message: copy.profileLoading,
                            loading: true,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                // Seed the form the first time a profile arrives, or after an
                // explicit pull-to-refresh once the fresh profile is ready.
                if (_seeded?.id != profile.id ||
                    (_forceReseed && state.isReady)) {
                  _forceReseed = false;
                  _seed(profile);
                }

                return RefreshIndicator(
                  onRefresh: () async {
                    _forceReseed = true;
                    await context.read<ProfileCubit>().load();
                  },
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                        _ReadOnlyAccountFacts(profile: profile),
                        const SizedBox(height: AppSpacing.lg),
                        AppTextField(
                          controller: _nameController,
                          hintText: copy.name,
                          semanticLabel: copy.nameLabel,
                          keyboardType: TextInputType.name,
                          textInputAction: TextInputAction.next,
                          focusNode: _nameFocusNode,
                          // `userName` holds a display name, and the backend
                          // stores spaces without complaint (verified live). The
                          // shared username pattern rejects spaces, so only
                          // presence is checked here.
                          validator: (value) => l10n
                              .validationMessage(Validators.requiredText(value)),
                          onSubmitted: (_) => _phoneFocusNode.requestFocus(),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        // Read-only on purpose: the backend reports success while
                        // discarding a changed address, so an editable field here
                        // would promise something it cannot deliver.
                        AppTextField(
                          controller: _emailController,
                          hintText: copy.email,
                          semanticLabel: copy.emailLabel,
                          keyboardType: TextInputType.emailAddress,
                          readOnly: true,
                          enabled: false,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          copy.emailChangeHint,
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: colors.mutedText),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        AppTextField(
                          controller: _phoneController,
                          hintText: copy.phone,
                          semanticLabel: copy.phone,
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.next,
                          focusNode: _phoneFocusNode,
                          validator: (value) => l10n
                              .validationMessage(Validators.phoneNumber(value)),
                          onSubmitted: (_) => _addressFocusNode.requestFocus(),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        AppTextField(
                          controller: _addressController,
                          hintText: copy.address,
                          semanticLabel: copy.address,
                          keyboardType: TextInputType.streetAddress,
                          textInputAction: TextInputAction.done,
                          focusNode: _addressFocusNode,
                          maxLines: 3,
                          minLines: 1,
                          validator: (value) => l10n
                              .validationMessage(Validators.requiredText(value)),
                          onSubmitted: (_) => _submit(),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        AppButton(
                          key: kEditProfileSubmitKey,
                          text: state.isSaving ? copy.saving : copy.save,
                          width: double.infinity,
                          loading: state.isSaving,
                          enabled: !state.isSaving,
                          semanticLabel: state.isSaving ? copy.saving : copy.save,
                          onPressed: _submit,
                        ),
                      ],
                    ),
                  ),
                ),
              );
              },
            ),
          )
        ),
      ),
    );
  }

  void _onStateChanged(
    BuildContext context,
    AppLocalizations l10n,
    ProfileState state,
  ) {
    _submitted = false;
    if (state.hasSaveFailure) {
      _showMessage(context, l10n.account.profileSaveFailed);
      return;
    }

    // Defensive only: the submitted address is always the profile's own, so
    // this can only fire if the server stores something different by itself.
    // It is a truthful warning, never a false success.
    if (state.emailChangeIgnored) {
      _showMessage(context, l10n.account.emailChangeNotApplied);
      return;
    }

    // A save that finished successfully re-reads the profile, so the state
    // carries the authoritative record: hand it back to the caller.
    if (state.isReady && !state.isSaving && state.profile != null) {
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop<UserProfile>(state.profile);
      }
    }
  }

  bool _submitted = false;

  void _submit() {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    // The endpoint clears every field it is not given, so the draft always
    // carries all four values: the unchanged ones come from the loaded profile
    // rather than from an empty field.
    final cubit = context.read<ProfileCubit>();
    if (cubit.state.isSaving) return;
    _submitted = true;
    cubit.update(_draft);
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

/// Read-only account facts the update endpoint cannot change.
class _ReadOnlyAccountFacts extends StatelessWidget {
  const _ReadOnlyAccountFacts({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    final copy = AppLocalizations.of(context).account;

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
          _FactRow(
            icon: profile.emailConfirmed
                ? Icons.verified_outlined
                : Icons.error_outline,
            label: copy.email,
            value: profile.emailConfirmed
                ? copy.emailVerified
                : copy.emailNotVerified,
          ),
          if (profile.hasPhoneNumber) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            _FactRow(
              icon: profile.phoneNumberConfirmed
                  ? Icons.verified_outlined
                  : Icons.error_outline,
              label: copy.phone,
              value: profile.phoneNumberConfirmed
                  ? copy.verified
                  : copy.notVerified,
            ),
          ],
          if (profile.role.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            _FactRow(
              icon: Icons.badge_outlined,
              label: copy.accountSection,
              value: profile.role,
            ),
          ],
        ],
      ),
    );
  }
}

class _FactRow extends StatelessWidget {
  const _FactRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    return Row(
      children: <Widget>[
        Icon(icon, size: 18, color: colors.mutedText),
        const SizedBox(width: AppSpacing.sm),
        Text(label, style: theme.textTheme.bodySmall),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.mutedText,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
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
      child: Padding(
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
