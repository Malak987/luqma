import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'app/app.dart';
import 'core/di/service_locator.dart';
import 'core/localization/app_localizations.dart';
import 'core/services/app_readiness_service.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/diagnostic_log.dart';
import 'features/splash/presentation/pages/splash_page.dart';
import 'core/notifications/push_notifications_service.dart';
import 'core/presentation/cubit/app_settings_cubit.dart';
import 'features/authentication/presentation/cubit/auth_session_cubit.dart';
import 'features/onboarding/presentation/cubit/onboarding_cubit.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Debug builds keep diagnostics. Profile and release do not, including
  // plugin logs that call debugPrint directly.
  if (!kDebugMode) {
    debugPrint = (String? message, {int? wrapWidth}) {};
  }

  runApp(const LuqmaStartup());
}

class LuqmaStartup extends StatefulWidget {
  const LuqmaStartup({super.key, this.configure});

  final Future<void> Function()? configure;

  @override
  State<LuqmaStartup> createState() => _LuqmaStartupState();
}

class _LuqmaStartupState extends State<LuqmaStartup> {
  bool _ready = false;
  final _startup = Stopwatch()..start();

  bool _timedFirstFrame = false;

  Future<void> _prepare(BuildContext context) async {
    if (!_timedFirstFrame) {
      _timedFirstFrame = true;
      logDiagnostic(() =>
          'Startup first framework frame in ${_startup.elapsedMilliseconds} ms');
    }
    await (widget.configure?.call() ?? configureDependencies());
    if (!mounted || !context.mounted) return;
    logDiagnostic(() =>
        'Startup dependencies ready in ${_startup.elapsedMilliseconds} ms');
    // Register after Flutter can draw. Onboarding assets and push setup are
    // independent of the local authentication and address gates.
    unawaited(AppReadinessService.prepareApp(context)
        .timeout(const Duration(seconds: 4))
        .catchError((Object _) =>
            logDiagnostic(() => 'Startup asset preload unavailable')));
    unawaited(sl<PushNotificationsService>().start());
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: SplashPage(
          readinessTask: _prepare,
          onSplashCompleted: () => setState(() => _ready = true),
        ),
      );
    }
    return MultiBlocProvider(
      providers: <BlocProvider<dynamic>>[
        BlocProvider<AppSettingsCubit>.value(value: sl<AppSettingsCubit>()),
        BlocProvider<AuthSessionCubit>.value(value: sl<AuthSessionCubit>()),
        BlocProvider<OnboardingCubit>(create: (_) => sl<OnboardingCubit>()),
      ],
      child: const LuqmaApp(startupSplashComplete: true),
    );
  }
}
