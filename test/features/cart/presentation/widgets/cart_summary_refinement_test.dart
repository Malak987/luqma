import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/core/theme/app_theme.dart';
import 'package:luqma_app/features/cart/presentation/widgets/cart_checkout_panel.dart';
import '../../support/cart_fixtures.dart';

void main() {
  testWidgets('selected offer shows the saving and reduces the checkout total',
      (tester) async {
    const locale = Locale('en');
    final copy = AppLocalizations(locale).cart;
    await tester.pumpWidget(MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(
        body: CartPriceBreakdown(
          subTotal: 125, estimatedDiscount: 25, estimatedFee: 30, stale: false,
        ),
      ),
    ));

    final discount = find.byKey(const Key('checkout_offer_discount'));
    expect(tester.widget<Text>(discount).data, '− ${copy.amount(25)}');
    expect(find.text(copy.amount(130)), findsOneWidget);
  });

  for (final locale in [const Locale('ar'), const Locale('en')]) {
    for (final dark in [false, true]) {
      testWidgets('summary uses server subtotal at 320px $locale dark=$dark',
          (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 640));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final copy = AppLocalizations(locale).cart;
        await tester.pumpWidget(MaterialApp(
          locale: locale,
          theme: dark ? AppTheme.dark : AppTheme.light,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: CartPriceBreakdown(
              subTotal: cart(items: [cartLine()]).copyWith(subTotal: 540).subTotal,
              stale: false,
            ),
          ),
        ));
        final subtotal = find.byKey(const Key('cart_subtotal'));
        expect(tester.widget<Text>(subtotal).data, copy.amount(540));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
