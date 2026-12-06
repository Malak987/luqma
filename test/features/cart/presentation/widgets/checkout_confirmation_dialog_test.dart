import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/core/theme/app_theme.dart';
import 'package:luqma_app/features/cart/presentation/widgets/checkout_confirmation_dialog.dart';

void main() {
  for (final locale in [const Locale('ar'), const Locale('en')]) {
    testWidgets('checkout confirmation fits narrow screens at 2x text ($locale)',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 420));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      bool? response;
      await tester.pumpWidget(MaterialApp(
        locale: locale,
        theme: AppTheme.dark,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(body: Builder(builder: (context) {
          return TextButton(
            onPressed: () async {
              response = await showDialog<bool>(
                context: context,
                builder: (_) => const CheckoutConfirmationDialog(),
              );
            },
            child: const Text('Open'),
          );
        })),
      ));

      for (final decision in [false, true]) {
        response = null;
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        final action = find.byKey(Key(decision ? 'checkout_send_confirm' : 'checkout_send_cancel'));
        await tester.ensureVisible(action);
        await tester.pumpAndSettle();
        expect(action.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(response, decision);
      }
    });
  }
}
