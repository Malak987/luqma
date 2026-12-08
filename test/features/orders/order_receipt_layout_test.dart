import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/core/theme/app_theme.dart';
import 'package:luqma_app/features/orders/domain/customer_order.dart';
import 'package:luqma_app/features/orders/presentation/order_details_page.dart';

void main() {
  testWidgets('receipt opens and reopens on a narrow layout with large text', (tester) async {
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
    final disclosure = find.widgetWithText(ListTile, l.orders.receipt);
    final trackingScroll = find.descendant(
      of: find.byType(OrderDetailsPage),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable &&
            axisDirectionToAxis(widget.axisDirection) == Axis.vertical,
      ),
    );
    Future<void> openReceipt() async {
      await tester.scrollUntilVisible(disclosure, 120, scrollable: trackingScroll);
      await Scrollable.ensureVisible(tester.element(disclosure), alignment: 0.5);
      await tester.pumpAndSettle();
      expect(disclosure.hitTestable(), findsOneWidget);
      await tester.tap(disclosure.hitTestable());
      await tester.pumpAndSettle();
    }

    await openReceipt();

    final sheet = find.byType(BottomSheet);
    expect(sheet, findsOneWidget);
    await tester.scrollUntilVisible(
      find.text(l.cart.total),
      120,
      scrollable: find.descendant(of: sheet, matching: find.byType(Scrollable)),
    );
    expect(find.text(l.cart.total), findsOneWidget);
    expect(find.textContaining('إضافة للصنف'), findsOneWidget);

    await tester.tap(find.descendant(of: sheet, matching: find.byIcon(Icons.close)));
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(find.text(l.cart.total), findsNothing);

    await openReceipt();
    expect(sheet, findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
