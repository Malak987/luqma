import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/core/theme/app_theme.dart';

/// Surface sizes swept by the responsive tests (portrait + one landscape).
const List<Size> sweepSizes = <Size>[
  Size(320, 640),
  Size(360, 720),
  Size(390, 780),
  Size(430, 860),
  Size(600, 1000),
  Size(768, 1024),
  Size(1024, 1366),
  Size(800, 360),
];

const List<double> sweepScales = <double>[0.8, 1.0, 1.3, 2.0];
const List<Locale> sweepLocales = <Locale>[Locale('ar'), Locale('en')];

/// Wraps [home] in a localized MaterialApp with a text-scale override.
Widget sweepApp({
  required Locale locale,
  required double scale,
  required Widget home,
  Widget Function(Widget app)? wrap,
}) {
  final app = MaterialApp(
    locale: locale,
    theme: AppTheme.light,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, child) => MediaQuery(
      data:
          MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: home,
  );
  return wrap == null ? app : wrap(app);
}

/// Registers one widget test per size/scale/locale combination. [body]
/// pumps the screen; the sweep asserts no layout exception was thrown.
void responsiveSweep(
  String name,
  Future<void> Function(WidgetTester tester, Locale locale, double scale) body,
) {
  for (final size in sweepSizes) {
    for (final scale in sweepScales) {
      for (final locale in sweepLocales) {
        testWidgets(
            '$name ${size.width.toInt()}x${size.height.toInt()} '
            'x$scale $locale', (tester) async {
          await tester.binding.setSurfaceSize(size);
          addTearDown(() => tester.binding.setSurfaceSize(null));
          await body(tester, locale, scale);
          // Set SWEEP_VERBOSE to let the framework print full diagnostics.
          if (!const bool.fromEnvironment('SWEEP_VERBOSE')) {
            expect(tester.takeException(), isNull);
          }
        });
      }
    }
  }
}
