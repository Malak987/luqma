import '../widgets/dining_activity.dart';
import '../../../../core/widgets/brand_header_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/storage/secure_storage_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_content_width.dart';
import '../../../../core/widgets/app_section_feedback.dart';
import '../../../address/domain/entities/address.dart';
import '../../../address/presentation/cubit/address_setup_cubit.dart';
import '../../../address/presentation/cubit/address_setup_state.dart';
import '../../../address/presentation/widgets/address_manager_sheet.dart';
import '../../../../core/presentation/cubit/app_settings_cubit.dart';
import '../../domain/entities/user_profile.dart';
import '../../domain/repositories/account_deletion_repository.dart';
import '../cubit/profile_cubit.dart';
import '../cubit/profile_state.dart';
import '../../../authentication/presentation/cubit/auth_session_cubit.dart';

/// Account tab: the signed-in user's profile, its editing, and preferences.
///
/// The profile itself comes from `GET /api/Account/GetProfile`. When no
/// [ProfileCubit] is reachable — a widget test that pumps this page on its own,
/// for instance — the page degrades to the name held in secure storage and
/// "currently unavailable" placeholders, exactly as it did before the profile
/// feature existed.
class AccountPage extends StatefulWidget {
  const AccountPage({this.onFavorites, super.key});
  final VoidCallback? onFavorites;

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  ProfileCubit? _profileCubit;
  bool _deletingAccount = false;

  @override
  void initState() {
    super.initState();
    _profileCubit = _resolveProfileCubit();
    // A refresh on every visit keeps the displayed profile honest: the email
    // shown here is the one the in-app password reset will use.
    _profileCubit?.load();
  }

  /// Prefers a cubit already in the tree, then the composition root, then
  /// nothing. Never throws: an absent profile feature must not break the tab.
  ProfileCubit? _resolveProfileCubit() {
    try {
      return context.read<ProfileCubit>();
    } catch (_) {
      // Not provided above this page.
    }
    try {
      return sl<ProfileCubit>();
    } catch (_) {
      // Dependency injection is not configured (isolated widget tests).
      return null;
    }
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _openEditProfile() async {
    final cubit = _profileCubit;
    if (cubit == null) {
      return;
    }
    final updated = await AppRouter.pushNamed<UserProfile>(
      context,
      AppRoutes.editProfile,
    );
    // The edit screen pops the authoritative record the server stored, so the
    // tab can adopt it without a second request.
    if (updated != null && mounted) {
      cubit.showProfile(updated);
    }
  }

  void _openChangePassword() {
    AppRouter.pushNamed<void>(context, AppRoutes.changePassword);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cubit = _profileCubit;

    // One BlocBuilder drives the whole tab, so the hero reacts to the profile
    // arriving exactly like the cards below it do.
    if (cubit == null) {
      return _scaffold(context, _content(context, l10n, null, null));
    }
    return BlocBuilder<ProfileCubit, ProfileState>(
      bloc: cubit,
      builder: (context, state) =>
          _scaffold(context, _content(context, l10n, cubit, state)),
    );
  }

  Widget _scaffold(BuildContext context, Widget content) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light
          .copyWith(statusBarColor: Colors.transparent),
      child: Material(
          color: colors.background, child: AppContentWidth(child: content)),
    );
  }

  bool _hasSettingsCubit(BuildContext context) =>
      context.findAncestorWidgetOfExactType<BlocProvider<AppSettingsCubit>>() !=
      null;

  Widget _content(
    BuildContext context,
    AppLocalizations l10n,
    ProfileCubit? cubit,
    ProfileState? state,
  ) {
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;

    return RefreshIndicator(
      onRefresh: () async {
        await _profileCubit?.load();
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      children: <Widget>[
        _ProfileHero(
          name: state?.profile?.name,
          email: state?.profile?.email,
        ),
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (state?.profile case final profile?)
                DiningActivity(key: ValueKey(profile.id), owner: profile.id),
              const SizedBox(height: AppSpacing.md),
              _SectionTitle(l10n.account.accountSection),
              const SizedBox(height: AppSpacing.sm),
              _ProfileDetailsGroup(children: [
                _AccountTile(
                  icon: Icons.receipt_long_outlined,
                  title: l10n.orders.myOrders,
                  onTap: () =>
                      AppRouter.pushNamed<void>(context, AppRoutes.myOrders),
                ),
                if (widget.onFavorites != null)
                  _AccountTile(
                      icon: Icons.favorite_border,
                      title: l10n.favorites.title,
                      onTap: widget.onFavorites!),
                _AccountTile(
                  key: const Key('account_edit_profile_tile'),
                  icon: Icons.person_outline,
                  title: l10n.account.editProfile,
                  subtitle: l10n.account.editProfileSubtitle,
                  onTap: _openEditProfile,
                ),
                _AccountTile(
                  key: const Key('account_change_password_tile'),
                  icon: Icons.lock_outline,
                  title: l10n.account.changePassword,
                  subtitle: l10n.account.changePasswordSubtitle,
                  onTap: _openChangePassword,
                ),
              ]),
              const SizedBox(height: AppSpacing.lg),
              _ProfileDetailsGroup(children: [
                ExpansionTile(
                  leading: const Icon(Icons.person_outline),
                  title: Text(l10n.account.overview),
                  children: [
                    if (cubit == null || state == null)
                      _OverviewFallback(l10n: l10n)
                    else
                      _OverviewSection(
                          state: state, l10n: l10n, onRetry: cubit.load),
                  ],
                ),
              ]),
              const SizedBox(height: AppSpacing.lg),
              _SectionTitle(l10n.account.appearance),
              const SizedBox(height: AppSpacing.sm),
              // The appearance controls need the settings cubit. When the tab
              // is pumped without one (a widget test on its own) they are left
              // out rather than throwing.
              if (_hasSettingsCubit(context)) ...<Widget>[
                _LanguageTile(
                  l10n: l10n,
                  labelStyle: theme.textTheme.labelLarge?.copyWith(
                    color: colors.link,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                _ThemeTile(
                  onChanged: (mode) =>
                      context.read<AppSettingsCubit>().setThemeMode(mode),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              if (sl.isRegistered<AccountDeletionRepository>())
                _AccountTile(
                  key: const Key('account_delete_tile'),
                  icon: Icons.delete_outline,
                  title: l10n.account.deleteAccount,
                  destructive: true,
                  trailing: _deletingAccount
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : null,
                  onTap: _deletingAccount ? null : _confirmDeleteAccount,
                ),
              _AccountTile(
                key: const Key('account_logout_tile'),
                icon: Icons.logout,
                title: l10n.account.logout,
                destructive: true,
                onTap: _deletingAccount ? null : () => _confirmLogout(context),
              ),
            ],
          ),
        ),
      ],
      ),
    );
  }

  Future<void> _confirmDeleteAccount() async {
    if (_deletingAccount) return;
    final l10n = AppLocalizations.of(context);
    final session = context.read<AuthSessionCubit>();
    setState(() => _deletingAccount = true);
    try {
      final phrase = l10n.account.deleteAccountPhrase;
      var matches = false;
      var submitting = false;
      var failed = false;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => StatefulBuilder(builder: (dialogContext, update) {
          return PopScope(
            canPop: !submitting,
            child: AlertDialog(
              scrollable: true,
              title: Text(l10n.account.deleteAccount),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.account.deleteAccountMessage),
                  const SizedBox(height: AppSpacing.md),
                  Text(l10n.account.deleteAccountInstruction),
                  Text(phrase,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    key: const Key('account_delete_phrase'),
                    enabled: !submitting,
                    decoration: InputDecoration(
                      labelText: l10n.account.deleteAccountConfirmation,
                    ),
                    onChanged: (value) => update(() {
                      matches = value.trim().toUpperCase() == phrase;
                      failed = false;
                    }),
                  ),
                  if (failed) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(l10n.account.deleteAccountFailed,
                        style: TextStyle(
                            color: Theme.of(dialogContext).colorScheme.error)),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: submitting
                      ? null
                      : () => Navigator.of(dialogContext).pop(),
                  child: Text(l10n.common.cancel),
                ),
                FilledButton(
                  key: const Key('account_delete_confirm'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(dialogContext).colorScheme.error,
                    foregroundColor:
                        Theme.of(dialogContext).colorScheme.onError,
                  ),
                  onPressed: !matches || submitting
                      ? null
                      : () async {
                          if (submitting) return;
                          update(() {
                            submitting = true;
                            failed = false;
                          });
                          try {
                            await session.deleteAccount(
                                confirm: () async => true);
                            if (dialogContext.mounted)
                              Navigator.of(dialogContext).pop();
                          } catch (_) {
                            if (dialogContext.mounted) {
                              update(() {
                                submitting = false;
                                failed = true;
                              });
                            }
                          }
                        },
                  child: submitting
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(l10n.account.deleteAccount),
                ),
              ],
            ),
          );
        }),
      );
    } finally {
      if (mounted) setState(() => _deletingAccount = false);
    }
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final session = context.read<AuthSessionCubit>();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.account.logoutConfirmTitle),
        content: Text(l10n.account.logoutConfirmMessage),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.common.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            child: Text(l10n.account.logout),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }

    // Signing out is the session cubit's job: the app-level auth switch reacts
    // to the unauthenticated state and shows login again.
    await session.logout();
  }
}

/// The profile cards, driven by the cubit.
///
/// Loading, load failure and a loaded profile each get their own presentation;
/// a save failure never clears the cards, because the profile on screen is
/// still the one the server last reported.
class _OverviewSection extends StatelessWidget {
  const _OverviewSection({
    required this.state,
    required this.l10n,
    required this.onRetry,
  });

  final ProfileState state;
  final AppLocalizations l10n;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    if (state.hasLoadFailure) {
      return AppSectionFeedback(
        icon: Icons.cloud_off_outlined,
        message: l10n.account.profileLoadFailed,
        action: _RetryButton(label: l10n.account.retry, onRetry: onRetry),
      );
    }

    final profile = state.profile;
    if (profile == null) {
      return AppSectionFeedback(
        icon: Icons.person_outline,
        message: l10n.account.profileLoading,
        loading: true,
      );
    }

    final copy = l10n.account;
    return _ProfileDetailsGroup(children: [
      _OverviewCard(
          icon: Icons.mail_outline,
          title: copy.email,
          value: profile.hasEmail ? profile.email : copy.unavailable,
          badge: profile.hasEmail
              ? _VerificationBadge(
                  verified: profile.emailConfirmed,
                  verifiedLabel: copy.verified,
                  unverifiedLabel: copy.notVerified)
              : null),
      _OverviewCard(
          icon: Icons.phone_outlined,
          title: copy.phone,
          value:
              profile.hasPhoneNumber ? profile.phoneNumber : copy.unavailable,
          badge: profile.hasPhoneNumber
              ? _VerificationBadge(
                  verified: profile.phoneNumberConfirmed,
                  verifiedLabel: copy.verified,
                  unverifiedLabel: copy.notVerified)
              : null),
      _OverviewCard(
          icon: Icons.home_outlined,
          title: copy.address,
          value: profile.hasAddress ? profile.address : copy.unavailable),
      const _ProfileAddressCard(),
      if (profile.createdAt != null)
        _OverviewCard(
            icon: Icons.event_outlined,
            title: copy.memberSince,
            value: _formatDate(profile.createdAt!)),
    ]);
  }
}

/// Shown when no profile cubit could be resolved, so the tab still renders.
class _OverviewFallback extends StatelessWidget {
  const _OverviewFallback({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final copy = l10n.account;
    return _ProfileDetailsGroup(children: [
      _OverviewCard(
          icon: Icons.phone_outlined,
          title: copy.phone,
          value: copy.unavailable),
      const _ProfileAddressCard(),
    ]);
  }
}

class _RetryButton extends StatelessWidget {
  const _RetryButton({required this.label, required this.onRetry});

  final String label;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return AppButton(text: label, onPressed: onRetry);
  }
}

class _VerificationBadge extends StatelessWidget {
  const _VerificationBadge({
    required this.verified,
    required this.verifiedLabel,
    required this.unverifiedLabel,
  });

  final bool verified;
  final String verifiedLabel;
  final String unverifiedLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    final tint = verified ? colors.accent : colors.mutedText;

    return Semantics(
      label: verified ? verifiedLabel : unverifiedLabel,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            verified ? Icons.verified_outlined : Icons.error_outline,
            size: 14,
            color: tint,
          ),
          const SizedBox(width: AppSpacing.xxs),
          Text(
            verified ? verifiedLabel : unverifiedLabel,
            style: theme.textTheme.labelSmall?.copyWith(color: tint),
          ),
        ],
      ),
    );
  }
}

/// Formats a date for display without pulling in a localization package.
String _formatDate(DateTime value) {
  final utc = value.toUtc();
  final month = utc.month.toString().padLeft(2, '0');
  final day = utc.day.toString().padLeft(2, '0');
  return '${utc.year}-$month-$day';
}

class _ProfileHero extends StatefulWidget {
  const _ProfileHero({this.name, this.email});

  /// Values come from the loaded profile; `null` falls back to secure storage.
  final String? name;
  final String? email;

  @override
  State<_ProfileHero> createState() => _ProfileHeroState();
}

class _ProfileHeroState extends State<_ProfileHero> {
  late final Future<String?> _storedName;

  @override
  void initState() {
    super.initState();
    _storedName = sl.isRegistered<SecureStorageService>()
        ? sl<SecureStorageService>().getUserName().catchError((_) => null)
        : Future<String?>.value(null);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    final copy = AppLocalizations.of(context).account;
    final theme = Theme.of(context);

    return BrandHeaderSurface(
        child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.lg),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(copy.title,
                        style: theme.textTheme.headlineSmall?.copyWith(
                            color: colors.onPrimary,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: AppSpacing.xs),
                    Text(copy.profileSubtitle,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: colors.onPrimary)),
                    const SizedBox(height: AppSpacing.lg),
                    FutureBuilder<String?>(
                        future: _storedName,
                        builder: (context, snapshot) {
                          final stored = snapshot.data?.trim();
                          final fromProfile = widget.name?.trim();
                          final displayName =
                              (fromProfile != null && fromProfile.isNotEmpty)
                                  ? fromProfile
                                  : (stored == null || stored.isEmpty
                                      ? copy.unavailable
                                      : stored);
                          final displayEmail = widget.email?.trim();
                          return Container(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            decoration: BoxDecoration(
                                color: colors.onPrimary.withValues(alpha: .12),
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(
                                    color: colors.onPrimary
                                        .withValues(alpha: .20))),
                            child: Row(children: [
                              CircleAvatar(
                                  radius: 24,
                                  backgroundColor:
                                      colors.onPrimary.withValues(alpha: .18),
                                  child: Icon(Icons.person_outline,
                                      color: colors.onPrimary, size: 24)),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                  child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(displayName,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleLarge
                                          ?.copyWith(
                                              color: colors.onPrimary,
                                              fontWeight: FontWeight.w800)),
                                  if (displayEmail != null &&
                                      displayEmail.isNotEmpty) ...<Widget>[
                                    const SizedBox(height: AppSpacing.xxs),
                                    Text(displayEmail,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                                color: colors.onPrimary
                                                    .withValues(alpha: .85))),
                                  ],
                                ],
                              )),
                            ]),
                          );
                        }),
                  ]),
            )));
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Text(text,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: (Theme.of(context).extension<AppSemanticColors>() ??
                  AppSemanticColors.light)
              .mutedText,
          fontWeight: FontWeight.w700));
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard(
      {required this.icon,
      required this.title,
      required this.value,
      this.onTap,
      this.badge});
  final IconData icon;
  final String title, value;
  final VoidCallback? onTap;
  final Widget? badge;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    return ListTile(
      leading: Icon(icon, color: colors.link),
      title: Text(title, style: Theme.of(context).textTheme.labelMedium),
      subtitle: badge == null
          ? Text(value, style: Theme.of(context).textTheme.bodyLarge)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 2),
                badge!,
              ],
            ),
      trailing:
          onTap == null ? null : const Icon(Icons.arrow_forward_ios, size: 16),
      onTap: onTap,
    );
  }
}

class _ProfileAddressCard extends StatelessWidget {
  const _ProfileAddressCard();

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).account;
    AddressSetupCubit? cubit;
    try {
      cubit = context.read<AddressSetupCubit>();
    } catch (_) {
      cubit = null;
    }
    if (cubit == null) {
      return _OverviewCard(
        icon: Icons.location_on_outlined,
        title: copy.deliveryAddress,
        value: copy.unavailable,
      );
    }
    return BlocSelector<AddressSetupCubit, AddressSetupState, Address?>(
      bloc: cubit,
      selector: (state) => state.selectedAddress,
      builder: (context, address) => _OverviewCard(
          icon: Icons.location_on_outlined,
          title: copy.deliveryAddress,
          value: address == null
              ? copy.unavailable
              : [address.title, address.city]
                  .where((e) => e.trim().isNotEmpty)
                  .join('، '),
          onTap: () => showAddressManagerSheet(context)),
    );
  }
}

/// Theme picker. Reads the settings cubit when it is in the tree; when it is
/// not (a widget test pumping this page on its own) the row simply does not
/// render, so the page degrades instead of throwing.
class _ThemeTile extends StatelessWidget {
  const _ThemeTile({required this.onChanged});

  final ValueChanged<ThemeMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final cubit = context.watch<AppSettingsCubit>();
    final l10n = AppLocalizations.of(context).common;
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;

    return Container(
      key: const Key('account_theme_tile'),
      padding: const EdgeInsets.all(AppSpacing.sm),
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
              Icon(Icons.brightness_6_outlined, color: colors.headingText),
              const SizedBox(width: AppSpacing.sm),
              Text(l10n.theme, style: theme.textTheme.titleSmall),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<ThemeMode>(
              key: const Key('account_theme_selector'),
              showSelectedIcon: false,
              selected: <ThemeMode>{cubit.state.themeMode},
              onSelectionChanged: (selection) => onChanged(selection.first),
              segments: <ButtonSegment<ThemeMode>>[
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.system,
                  label: Text(l10n.themeSystem),
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.light,
                  label: Text(l10n.themeLight),
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.dark,
                  label: Text(l10n.themeDark),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Language row. Reads the settings cubit, so it is only built when one is in
/// the tree.
class _LanguageTile extends StatelessWidget {
  const _LanguageTile({required this.l10n, required this.labelStyle});

  final AppLocalizations l10n;
  final TextStyle? labelStyle;

  @override
  Widget build(BuildContext context) {
    final cubit = context.watch<AppSettingsCubit>();
    return _AccountTile(
      key: const Key('account_language_tile'),
      icon: Icons.language,
      title: l10n.common.language,
      subtitle: l10n.account.languageSubtitle,
      trailing: Text(
        cubit.state.locale.languageCode == 'ar'
            ? l10n.common.languageArabic
            : l10n.common.languageEnglish,
        style: labelStyle,
      ),
      onTap: cubit.toggleLocale,
    );
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.trailing,
    this.destructive = false,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final bool destructive;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    final tint = destructive ? theme.colorScheme.error : colors.headingText;

    return ListTile(
      leading: Icon(icon, color: tint),
      title:
          Text(title, style: theme.textTheme.titleSmall?.copyWith(color: tint)),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: trailing ??
          (destructive ? null : const Icon(Icons.arrow_forward_ios, size: 16)),
      onTap: onTap,
    );
  }
}

class _ProfileDetailsGroup extends StatelessWidget {
  const _ProfileDetailsGroup({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: colors.border)),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) Divider(height: 1, color: colors.divider),
          children[i],
        ],
      ]),
    );
  }
}
