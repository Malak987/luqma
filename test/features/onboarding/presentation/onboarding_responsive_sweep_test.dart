import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/storage/preferences_storage_service.dart';
import 'package:luqma_app/features/onboarding/presentation/cubit/onboarding_cubit.dart';
import 'package:luqma_app/features/onboarding/presentation/pages/onboarding_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../support/responsive_sweep.dart';

void main() {
  responsiveSweep('onboarding', (tester, locale, scale) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final cubit = OnboardingCubit(
      preferencesStorageService: PreferencesStorageService(prefs),
    );
    addTearDown(cubit.close);
    await tester.pumpWidget(sweepApp(
      locale: locale,
      scale: scale,
      home: BlocProvider<OnboardingCubit>.value(
        value: cubit,
        child: const OnboardingPage(),
      ),
    ));
    await tester.pumpAndSettle();
    // Visit every slide (the last tap stays on the final slide).
    const next = Key('onboarding_next_button');
    for (var i = 0; i < 2; i++) {
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(next));
      await tester.pumpAndSettle();
    }
  });
}
