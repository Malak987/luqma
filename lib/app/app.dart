import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/constants/app_constants.dart';
import '../core/localization/app_localizations.dart';
import '../core/presentation/cubit/app_settings_cubit.dart';
import '../core/presentation/cubit/app_settings_state.dart';
import '../core/routing/app_router.dart';
import '../core/notifications/notification_tap_router.dart';
import '../core/theme/app_theme.dart';
import '../features/authentication/login/presentation/cubit/login_cubit.dart';
import '../features/authentication/login/presentation/pages/login_page.dart';
import '../features/authentication/presentation/cubit/auth_session_cubit.dart';
import '../features/authentication/presentation/cubit/auth_session_state.dart';
import '../features/address/presentation/pages/address_gate.dart';
import '../features/onboarding/presentation/cubit/onboarding_cubit.dart';
import '../features/onboarding/presentation/cubit/onboarding_state.dart';
import '../features/onboarding/presentation/pages/onboarding_page.dart';
import '../features/splash/presentation/pages/splash_page.dart';
import '../features/shell/presentation/pages/main_shell_page.dart';
import '../core/di/service_locator.dart';
import 'startup_home_preparation.dart';

class LuqmaApp extends StatefulWidget {
  const LuqmaApp({
    this.startupSplashComplete = false,
    this.sessionRestorationStarted = false,
    super.key,
  });

  final bool startupSplashComplete;
  final bool sessionRestorationStarted;

  @override
  State<LuqmaApp> createState() => _LuqmaAppState();
}

class _LuqmaAppState extends State<LuqmaApp> with WidgetsBindingObserver {
  AuthSessionCubit? _session;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }

      _session = context.read<AuthSessionCubit>();
      if (!widget.sessionRestorationStarted) _session?.checkSession();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session?.cancelSessionCheck();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final session = _session;
    if (state == AppLifecycleState.resumed &&
        session?.state.status == AuthSessionStatus.unavailable) {
      session?.checkSession();
    }
  }

  @override
  void didChangeAccessibilityFeatures() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = WidgetsBinding.instance.platformDispatcher
            .accessibilityFeatures.disableAnimations ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    final themeAnimationDuration =
        disableAnimations ? Duration.zero : const Duration(milliseconds: 300);

    return BlocBuilder<AppSettingsCubit, AppSettingsState>(
      buildWhen: (previous, current) => previous != current,
      builder: (context, settings) {
        return MaterialApp(
          title: AppConstants.applicationName,
          debugShowCheckedModeBanner: false,

          // ------------------------------------------------------------
          // Theme
          // ------------------------------------------------------------

          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: settings.themeMode,
          themeAnimationDuration: themeAnimationDuration,

          // ------------------------------------------------------------
          // Localization
          // ------------------------------------------------------------

          locale: settings.locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,

          localeResolutionCallback: (locale, supportedLocales) {
            final languageCode = locale?.languageCode;

            return supportedLocales.firstWhere(
              (supported) => supported.languageCode == languageCode,
              orElse: () => supportedLocales.first,
            );
          },

          // ------------------------------------------------------------
          // Routing
          // ------------------------------------------------------------

          navigatorKey: sl.isRegistered<NotificationTapRouter>()
              ? sl<NotificationTapRouter>().navigatorKey
              : null,
          onGenerateRoute: AppRouter.onGenerateRoute,

          // ------------------------------------------------------------
          // Initial screen
          // ------------------------------------------------------------

          home: widget.startupSplashComplete
              ? const _RootFlowGate()
              : const _AppStartupGate(),
        );
      },
    );
  }
}

// -----------------------------------------------------------------------------
// Loading Screen
// -----------------------------------------------------------------------------

class _AuthLoadingScreen extends StatelessWidget {
  const _AuthLoadingScreen();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Center(
        child: CircularProgressIndicator(
          color: isDark
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Authenticated Home — now gated by Address existence (Phase 3 Step 2)
// -----------------------------------------------------------------------------

class _AuthenticatedHomeScreen extends StatelessWidget {
  const _AuthenticatedHomeScreen();

  @override
  Widget build(BuildContext context) {
    // Preserve AuthSessionCubit: it only decides authenticated vs unauthenticated.
    // The address gate must not duplicate auth logic and must not expose Home
    // before the address check finishes.
    final prepared = context.read<StartupHomePreparation?>()?.activeSession;
    return AuthenticatedAddressGate(
      preparedAddress: prepared?.addresses,
      shell: prepared == null ? null : MainShellPage(preparedHome: prepared),
    );
  }
}

// -----------------------------------------------------------------------------
// App Startup Gate
// -----------------------------------------------------------------------------

class _AppStartupGate extends StatefulWidget {
  const _AppStartupGate();

  @override
  State<_AppStartupGate> createState() => _AppStartupGateState();
}

class _AppStartupGateState extends State<_AppStartupGate> {
  bool _hasCompletedSplash = false;

  void _onSplashCompleted() {
    if (mounted && !_hasCompletedSplash) {
      setState(() {
        _hasCompletedSplash = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasCompletedSplash) {
      return SplashPage(
        onSplashCompleted: _onSplashCompleted,
      );
    }

    return const _RootFlowGate();
  }
}

// -----------------------------------------------------------------------------
// Root Flow Gate
// -----------------------------------------------------------------------------

class _RootFlowGate extends StatelessWidget {
  const _RootFlowGate();

  @override
  Widget build(BuildContext context) {
    final rootContent = BlocBuilder<OnboardingCubit, OnboardingState>(
      buildWhen: (previous, current) =>
          previous.isCompleted != current.isCompleted ||
          previous.isReviewMode != current.isReviewMode,
      builder: (context, onboardingState) {
        if (!onboardingState.isCompleted && !onboardingState.isReviewMode) {
          return const OnboardingPage();
        }

        return BlocBuilder<AuthSessionCubit, AuthSessionState>(
          buildWhen: (previous, current) => previous.status != current.status,
          builder: (context, authState) {
            switch (authState.status) {
              case AuthSessionStatus.initial:
              case AuthSessionStatus.checking:
                return const _AuthLoadingScreen();

              case AuthSessionStatus.unavailable:
                return Scaffold(
                  body: Center(
                    child: TextButton.icon(
                      onPressed: context.read<AuthSessionCubit>().checkSession,
                      icon: const Icon(Icons.refresh),
                      label: Text(AppLocalizations.of(context).cart.retry),
                    ),
                  ),
                );

              case AuthSessionStatus.unauthenticated:
                return BlocProvider<LoginCubit>(
                  create: (_) => sl<LoginCubit>(),
                  child: const LoginPage(),
                );

              case AuthSessionStatus.authenticated:
                return const _AuthenticatedHomeScreen();
            }
          },
        );
      },
    );

    try {
      context.read<OnboardingCubit>();
      return rootContent;
    } catch (_) {
      return BlocProvider<OnboardingCubit>(
        create: (_) => sl<OnboardingCubit>(),
        child: rootContent,
      );
    }
  }
}
