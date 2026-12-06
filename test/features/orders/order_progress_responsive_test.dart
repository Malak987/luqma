import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/core/theme/app_theme.dart';
import 'package:luqma_app/features/orders/presentation/order_tracking.dart';

void main() {
  for (final locale in [const Locale('ar'), const Locale('en')]) {
    testWidgets('order stages wrap as tiles with large text ($locale)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MaterialApp(
        locale: locale,
        theme: AppTheme.light,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: const Scaffold(body: SingleChildScrollView(
          child: OrderProgressPanel(status: 2, orderType: 2),
        )),
      ));
      await tester.pumpAndSettle();
      final arabic = locale.languageCode == 'ar';
      final first = find.text(arabic ? 'استلام الطلب' : 'Received');
      final last = find.text(arabic ? 'التسليم' : 'Delivered');
      expect(tester.getTopLeft(last).dy, greaterThan(tester.getTopLeft(first).dy));
      expect(tester.takeException(), isNull);
    });
  }
}
