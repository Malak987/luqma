import 'dart:async';

import 'package:luqma_app/features/splash/presentation/pages/splash_page.dart';

import '../../../support/responsive_sweep.dart';

void main() {
  responsiveSweep('splash', (tester, locale, scale) async {
    final never = Completer<void>();
    await tester.pumpWidget(sweepApp(
      locale: locale,
      scale: scale,
      home: SplashPage(
        onSplashCompleted: () {},
        readinessTask: (_) => never.future,
        safetyTimeout: const Duration(hours: 1),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 500));
  });
}
