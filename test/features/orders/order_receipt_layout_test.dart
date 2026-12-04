import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/core/theme/app_theme.dart';
import 'package:luqma_app/features/orders/domain/customer_order.dart';
import 'package:luqma_app/features/orders/presentation/order_details_page.dart';

void main() {
  testWidgets('receipt expands on a narrow layout with large text and long values', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const locale = Locale('ar');
    final l = AppLocalizations(locale);
    const order = CustomerOrder(
      id: 'order',
      orderType: 0,
      status: 5,
      subTotal: 9999999,
      totalAmount: 9999999,
      items: [OrderLine(
        nameAr: 'طبق الطلب',
        quantity: 1,
        unitPrice: 9999999,
        lineTotal: 9999999,
        addons: [OrderAddon(nameAr: 'إضافة للصنف', price: 100)],
      )],
    );
    await tester.pumpWidget(MaterialApp(
      locale: locale,
      theme: AppTheme.light,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.7)),
        child: child!,
      ),
      home: const OrderDetailsPage(order),
    ));
    await tester.scrollUntilVisible(find.text(l.orders.receipt), 180);
    await tester.tap(find.text(l.orders.receipt));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text(l.cart.total), 180);
    expect(find.text(l.cart.total), findsOneWidget);
    expect(find.textContaining('إضافة للصنف'), findsOneWidget);
    final disclosure = find.text(l.orders.receipt);
    await tester.ensureVisible(disclosure);
    await tester.tap(disclosure);
    await tester.pump();
    expect(find.text(l.cart.total), findsNothing);
    await tester.tap(disclosure);
    await tester.pump();
    expect(find.text(l.cart.total), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
