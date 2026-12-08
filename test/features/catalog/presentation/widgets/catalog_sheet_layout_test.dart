import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/features/catalog/domain/entities/menu_item.dart';
import 'package:luqma_app/features/catalog/presentation/widgets/menu_item_details_sheet.dart';
import 'package:luqma_app/features/catalog/presentation/widgets/price_range_sheet.dart';

import '../../../../support/responsive_sweep.dart';
import '../../support/menu_fixtures.dart';

void main() {
  for (final locale in sweepLocales) {
    testWidgets('product add-ons and confirmation fit short landscape $locale',
        (tester) async {
      tester.view.physicalSize = const Size(640, 320);
      tester.view.devicePixelRatio = 1;
      tester.view.padding =
          const FakeViewPadding(top: 24, bottom: 16, left: 20);
      addTearDown(tester.view.reset);
      MenuItemSelection? selection;
      final product = menuItem(addons: const [
        MenuItemAddon(
          id: addonId,
          nameEn: 'Extra cheese with special sauce',
          nameAr: 'جبنة إضافية مع صوص خاص',
          price: 12,
        ),
      ]);
      await tester.pumpWidget(sweepApp(
        locale: locale,
        scale: 2,
        home: Scaffold(
          body: Builder(builder: (context) {
            return TextButton(
              onPressed: () async {
                selection = await showModalBottomSheet<MenuItemSelection>(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  builder: (_) => MenuItemDetailsSheet(item: product),
                );
              },
              child: const Icon(Icons.open_in_new),
            );
          }),
        ),
      ));
      await tester.tap(find.byIcon(Icons.open_in_new));
      await tester.pumpAndSettle();

      final list = find.byKey(const PageStorageKey('menu_details_scroll'));
      expect(tester.getSize(list).height, greaterThanOrEqualTo(90));
      final addon = find.byKey(const ValueKey('menu_addon_$addonId'));
      await tester.scrollUntilVisible(addon, 72,
          scrollable:
              find.descendant(of: list, matching: find.byType(Scrollable)));
      await tester.pumpAndSettle();
      await tester.tap(addon.hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('menu_add_to_cart')).hitTestable());
      await tester.pumpAndSettle();

      expect(selection?.addonIds, {addonId});
      expect(tester.takeException(), isNull);
    });

    testWidgets('budget action stays above the landscape keyboard $locale',
        (tester) async {
      tester.view.physicalSize = const Size(640, 320);
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = const FakeViewPadding(bottom: 140);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(sweepApp(
        locale: locale,
        scale: 2,
        home: Scaffold(
          body: Builder(builder: (context) {
            return TextButton(
              onPressed: () => PriceRangeSheet.show(context, ceiling: 99999),
              child: const Icon(Icons.open_in_new),
            );
          }),
        ),
      ));
      await tester.tap(find.byIcon(Icons.open_in_new));
      await tester.pumpAndSettle();

      final apply = find.byKey(const Key('price_range_apply'));
      await tester.ensureVisible(apply);
      await tester.pumpAndSettle();
      expect(tester.getBottomRight(apply).dy, lessThanOrEqualTo(180));
      await tester.tap(apply.hitTestable());
      await tester.pumpAndSettle();
      expect(find.byType(PriceRangeSheet), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
