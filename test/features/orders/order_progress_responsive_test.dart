import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/core/theme/app_theme.dart';
import 'package:luqma_app/features/orders/presentation/order_tracking.dart';
import 'package:luqma_app/features/orders/presentation/order_progress_map.dart';

void main() {
  for (final locale in [const Locale('ar'), const Locale('en')]) {
    for (final (width, scale) in [(320.0, 2.0), (390.0, 1.2), (1024.0, .8)]) {
      testWidgets(
          'order stages stay in one row at width $width, scale $scale ($locale)',
          (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 640));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(MaterialApp(
          locale: locale,
          theme: AppTheme.light,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const Scaffold(
              body: SingleChildScrollView(
            child: OrderProgressPanel(status: 2, orderType: 2),
          )),
        ));
        await tester.pumpAndSettle();
        final arabic = locale.languageCode == 'ar';
        final first = find.text(arabic ? 'استلام الطلب' : 'Received');
        final last = find.text(arabic ? 'التسليم' : 'Delivered');
        expect(tester.getTopLeft(last).dy, tester.getTopLeft(first).dy);
        final row = find.byKey(const Key('order_progress_stages'));
        expect(tester.getTopLeft(find.byType(OrderProgressMap)).dy,
            closeTo(tester.getBottomLeft(row).dy + 8, .1));
        final scroll = tester.state<ScrollableState>(
          find.descendant(of: row, matching: find.byType(Scrollable)),
        );
        expect(scroll.position.maxScrollExtent,
            width == 320 ? greaterThan(0) : greaterThanOrEqualTo(0));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
