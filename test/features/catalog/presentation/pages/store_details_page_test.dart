import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:luqma_app/features/catalog/domain/queries/catalog_paging.dart';
import 'package:luqma_app/features/catalog/domain/usecases/get_active_menu_categories_use_case.dart';
import 'package:luqma_app/features/catalog/domain/usecases/get_menu_items_use_case.dart';
import 'package:luqma_app/features/catalog/presentation/cubit/store_menu_cubit.dart';
import 'package:luqma_app/features/catalog/presentation/widgets/menu_category_tabs.dart';
import 'package:luqma_app/features/catalog/presentation/widgets/menu_item_card.dart';
import 'package:luqma_app/features/catalog/presentation/widgets/store_details_header.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/core/theme/app_theme.dart';
import 'package:luqma_app/features/catalog/presentation/pages/store_details_page.dart';

import 'package:luqma_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:luqma_app/features/catalog/domain/entities/menu_item.dart';

import '../../support/menu_fixtures.dart';
import '../../support/cart_test_provider.dart';

void main() {
  testWidgets('cover reaches the status bar while back remains below it',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 28);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: withMenu(StoreDetailsPage(store: store())),
    ));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(StoreDetailsHeader)).dy, 0);
    expect(tester.getTopLeft(find.byKey(const Key('store_back'))).dy,
        greaterThanOrEqualTo(28));
    expect(tester.takeException(), isNull);
  });

  testWidgets('order controls disable when all fulfillment methods are off',
      (tester) async {
    final snapshot = store()
        .withKnownFulfillment((pickup: false, dineIn: false, delivery: false));
    final item = menuItem();
    final repository = FakeMenuRepository()
      ..onItems = (_) async => menuPage(items: [item]);
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      theme: AppTheme.light,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: withMenu(StoreDetailsPage(store: snapshot), repository: repository),
    ));
    await tester.pumpAndSettle();

    final card = find.byType(MenuItemCard);
    await tester.scrollUntilVisible(card, 200,
        scrollable: find
            .descendant(
                of: find.byKey(const PageStorageKey('store_details_scroll')),
                matching: find.byType(Scrollable))
            .first);
    expect(tester.widget<MenuItemCard>(card).onAdd, isNull);
    final name = find.descendant(of: card, matching: find.text(item.nameEn));
    await Scrollable.ensureVisible(tester.element(name), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(name.hitTestable());
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('menu_add_to_cart')))
            .onPressed,
        isNull);
    expect(find.text(const AppLocalizations(Locale('en')).orders.noFulfillment),
        findsOneWidget);
  });

  for (final locale in [const Locale('ar'), const Locale('en')]) {
    for (final dark in [false, true]) {
      for (final open in [false, true]) {
        testWidgets(
            '${locale.languageCode} ${dark ? 'dark' : 'light'} snapshot status=$open',
            (tester) async {
          await tester.binding.setSurfaceSize(const Size(320, 568));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final snapshot = store(
              open: open,
              nameEn: 'Nile Kitchen with a long store name',
              nameAr: 'مطعم النيل مع اسم مطعم طويل لاختبار العرض');
          await tester.pumpWidget(MaterialApp(
            locale: locale,
            theme: dark ? AppTheme.dark : AppTheme.light,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    textScaler: const TextScaler.linear(2),
                    disableAnimations: true),
                child: child!),
            home: withMenu(StoreDetailsPage(store: snapshot)),
          ));
          await tester.pumpAndSettle();
          final copy = AppLocalizations(locale).catalog;
          expect(
              find.text(locale.languageCode == 'ar'
                  ? snapshot.nameAr
                  : snapshot.nameEn),
              findsOneWidget);
          expect(find.text(open ? copy.open : copy.closed), findsOneWidget);
          expect(find.text(storeId), findsNothing);
          expect(find.text(categoryId), findsNothing);
          expect(find.byIcon(Icons.restaurant_outlined), findsWidgets);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets(
      'appending menu items and revealing their tab preserves vertical scroll',
      (tester) async {
    final nextPage = Completer<CatalogPage<MenuItem>>();
    final repository = FakeMenuRepository()
      ..categories = [
        menuCategory(),
        menuCategory(id: otherMenuCategoryId, order: 2, nameEn: 'Sides'),
      ]
      ..onItems = (query) async {
        if (query.filters.saleOnly) return menuPage();
        if (query.pageNumber == 2) return nextPage.future;
        return menuPage(
          items: [
            for (var index = 0; index < 12; index++)
              menuItem(id: 'first-$index', compare: 25),
          ],
          pages: 2,
          count: 20,
          next: true,
        );
      };
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      theme: AppTheme.light,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: withMenu(StoreDetailsPage(store: store()), repository: repository),
    ));
    await tester.pumpAndSettle();
    final scroll = tester
        .widget<CustomScrollView>(
          find.byKey(const PageStorageKey('store_details_scroll')),
        )
        .controller!
        .position;

    scroll.jumpTo(scroll.maxScrollExtent - 180);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(repository.queries.where((query) => query.pageNumber == 2),
        hasLength(1));
    final beforeAppend = scroll.pixels;
    final firstPageAnchor = find.byKey(const ValueKey('menu_item_first-8'));
    final rowBefore = tester.getTopLeft(firstPageAnchor).dy;
    nextPage.complete(menuPage(
      number: 2,
      pages: 2,
      count: 20,
      previous: true,
      items: [
        menuItem(
            id: 'first-8', category: otherMenuCategoryId, nameEn: 'Duplicate'),
        for (var index = 0; index < 8; index++)
          menuItem(
              id: 'second-$index', category: otherMenuCategoryId, compare: 25),
      ],
    ));
    await tester.pumpAndSettle();
    expect(scroll.pixels, closeTo(beforeAppend, 1));
    expect(tester.getTopLeft(firstPageAnchor).dy, closeTo(rowBefore, 1));
    expect(find.text('Duplicate'), findsNothing);

    final tabs = tester.widget<MenuCategoryTabs>(find.byType(MenuCategoryTabs));
    final heading = tester.element(find.byKey(
      const ValueKey('menu_section_$otherMenuCategoryId/second-0'),
    ));
    final box = heading.findRenderObject()! as RenderBox;
    final nextOffset = scroll.pixels +
        box.localToGlobal(Offset.zero).dy -
        MenuCategoryTabsDelegate.barHeight +
        20;
    scroll.jumpTo(nextOffset);
    await tester.pumpAndSettle();
    expect(tabs.sections.active.value, otherMenuCategoryId);
    expect(scroll.pixels, closeTo(nextOffset, 1));
  });

  testWidgets('opens the information page with the store phone',
      (tester) async {
    final snapshot = store(phoneNumber: '+20 100 000 0000');
    await tester.pumpWidget(MaterialApp(
        locale: const Locale('ar'),
        theme: AppTheme.light,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: withMenu(StoreDetailsPage(store: snapshot))));
    await tester.pumpAndSettle();
    final name = find.text(snapshot.nameAr);
    await tester.ensureVisible(name);
    await tester.tap(name);
    await tester.pumpAndSettle();
    expect(find.text('معلومات المتجر'), findsOneWidget);
    expect(find.text('الهاتف'), findsOneWidget);
    expect(find.text('+20 100 000 0000'), findsOneWidget);
  });

  testWidgets(
      'missing optional metadata uses honest fallback and no fake hours/prices',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      theme: AppTheme.light,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: withMenu(StoreDetailsPage(store: store(address: null))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Nile Kitchen'), findsOneWidget);
    expect(find.byIcon(Icons.location_on_outlined), findsNothing);
    final categoryTabs = find.byType(MenuCategoryTabs);
    await tester.ensureVisible(categoryTabs);
    await tester.pumpAndSettle();
    expect(categoryTabs, findsOneWidget);
    expect(
      find.descendant(of: categoryTabs, matching: find.text('All categories')),
      findsOneWidget,
    );
    expect(find.textContaining('4.8'), findsNothing);
    expect(find.textContaining('Free delivery'), findsNothing);
    expect(find.byIcon(Icons.shopping_bag), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

// Preserve all snapshot/header assertions while supplying the newly authorized
// route-scoped menu dependency. No Store/GetById dependency exists.
Widget withMenu(Widget child, {FakeMenuRepository? repository}) {
  final menuRepository = repository ?? FakeMenuRepository();
  return withTestCart(BlocProvider<StoreMenuCubit>(
    create: (_) => StoreMenuCubit(
        storeId: storeId,
        getCategories: GetActiveMenuCategoriesUseCase(menuRepository),
        getItems: GetMenuItemsUseCase(menuRepository),
        paging: const CatalogPaging()),
    child: child,
  ));
}
