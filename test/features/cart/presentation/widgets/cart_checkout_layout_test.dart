import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/core/theme/app_theme.dart';
import 'package:luqma_app/features/cart/presentation/widgets/cart_checkout_panel.dart';

void main() {
  testWidgets(
      'checkout spans the available width and single-flights navigation',
      (tester) async {
    final payment = Completer<void>();
    var taps = 0;
    await tester.binding.setSurfaceSize(const Size(320, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(2)),
        child: child!,
      ),
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: CartCheckoutPanel(onCheckout: () async {
              taps++;
              await payment.future;
            }),
          ),
        ),
      ),
    ));
    final button = find.byType(ElevatedButton);
    expect(tester.getSize(button).width, 288);
    await tester.tap(button);
    await tester.tap(button);
    await tester.pump();
    expect(taps, 1);
    payment.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  for (final locale in [const Locale('ar'), const Locale('en')]) {
    for (final dark in [false, true]) {
      testWidgets('summary fits narrow large-text screen $locale dark=$dark',
          (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 600));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(MaterialApp(
          locale: locale,
          theme: dark ? AppTheme.dark : AppTheme.light,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
              body: SingleChildScrollView(
                  child: const CartPriceBreakdown(
            subTotal: 12345.67,
            stale: false,
          ))),
        ));
        await tester.pump();
        expect(find.byKey(const Key('cart_subtotal')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
