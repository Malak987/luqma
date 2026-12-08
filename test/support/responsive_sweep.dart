import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/core/theme/app_theme.dart';

/// The portrait widths and short landscape sizes in the responsive matrix.
const List<Size> sweepSizes = <Size>[
  Size(320, 640),
  Size(360, 720),
  Size(375, 750),
  Size(390, 780),
  Size(412, 824),
  Size(430, 860),
  Size(480, 960),
  Size(600, 1024),
  Size(768, 1024),
  Size(1024, 1024),
  Size(640, 320),
  Size(800, 360),
];

const List<double> sweepScales = <double>[0.8, 1.0, 1.15, 1.3, 1.5, 2.0];
const List<Locale> sweepLocales = <Locale>[Locale('ar'), Locale('en')];

/// Wraps [home] in a localized MaterialApp with a text-scale override.
Widget sweepApp({
  required Locale locale,
  required double scale,
  required Widget home,
  RouteFactory? onGenerateRoute,
  Widget Function(Widget app)? wrap,
}) {
  final app = MaterialApp(
    theme: AppTheme.light,
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    onGenerateRoute: onGenerateRoute ??
        (settings) => MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const Scaffold(body: Text('stub')),
            ),
    builder: (context, child) => MediaQuery(
      data:
          MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: home,
  );
  return wrap?.call(app) ?? app;
}

/// Registers one testWidgets per (size, scale, locale) combination.
/// [body] pumps the screen; the sweep asserts no layout exception was thrown.
void responsiveSweep(
  String screen,
  Future<void> Function(WidgetTester tester, Locale locale, double scale) body,
) {
  for (final size in sweepSizes) {
    for (final scale in sweepScales) {
      for (final locale in sweepLocales) {
        testWidgets(
            '$screen ${size.width.toInt()}x${size.height.toInt()} '
            'x$scale ${locale.languageCode}', (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(disableAnimations: true);
          addTearDown(tester
              .binding.platformDispatcher.clearAccessibilityFeaturesTestValue);
          await body(tester, locale, scale);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
