import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/error/failures.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/core/theme/app_colors.dart';
import 'package:luqma_app/core/theme/app_theme.dart';
import 'package:luqma_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:luqma_app/features/catalog/domain/entities/menu_category.dart';
import 'package:luqma_app/features/catalog/domain/entities/menu_item.dart';
import 'package:luqma_app/features/catalog/domain/queries/catalog_paging.dart';
import 'package:luqma_app/features/catalog/domain/queries/menu_item_query.dart';
import 'package:luqma_app/features/catalog/domain/usecases/get_active_menu_categories_use_case.dart';
import 'package:luqma_app/features/catalog/domain/usecases/get_menu_items_use_case.dart';
import 'package:luqma_app/features/catalog/presentation/cubit/store_menu_cubit.dart';
import 'package:luqma_app/features/catalog/presentation/pages/store_details_page.dart';
import 'package:luqma_app/features/catalog/presentation/widgets/menu_category_tabs.dart';
import 'package:luqma_app/features/catalog/presentation/widgets/menu_item_card.dart';
import 'package:luqma_app/features/catalog/presentation/widgets/menu_item_details_sheet.dart';
import 'package:luqma_app/features/catalog/presentation/widgets/store_details_header.dart';

import '../../support/menu_fixtures.dart';
import '../../support/cart_test_provider.dart';

void main() {
  Future<(StoreMenuCubit, GlobalKey<_TestAppState>)> pumpMenu(
      WidgetTester tester, FakeMenuRepository repository,
      {bool settle = true,
      Size size = const Size(390, 844),
      Locale locale = const Locale('en'),
      bool dark = false,
      double scale = 1,
      bool reducedMotion = true}) async {
    final loadItems = repository.onItems;
    repository.onItems = (query) {
      if (query.filters.saleOnly || loadItems == null) {
        return Future.value(menuPage(number: query.pageNumber));
      }
      return loadItems(query);
    };
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final cubit = StoreMenuCubit(
        storeId: storeId,
        getCategories: GetActiveMenuCategoriesUseCase(repository),
        getItems: GetMenuItemsUseCase(repository),
        paging: const CatalogPaging());
    final key = GlobalKey<_TestAppState>();
    addTearDown(() async {
      if (!cubit.isClosed) await cubit.close();
    });
    await tester.pumpWidget(withTestCart(BlocProvider<StoreMenuCubit>.value(
        value: cubit,
        child: _TestApp(
            key: key,
            initialLocale: locale,
            initialDark: dark,
            scale: scale,
            reducedMotion: reducedMotion))));
    await tester.pump();
    if (settle) await tester.pumpAndSettle();
    return (cubit, key);
  }

  FakeMenuRepository readyRepository() {
    final repository = FakeMenuRepository()
      ..categories = [
        menuCategory(),
        menuCategory(
            id: otherMenuCategoryId,
            order: 0,
            nameAr: 'مقبلات',
            nameEn: 'Starters')
      ];
    repository.onItems = (q) async => menuPage(number: q.pageNumber, items: [
          menuItem(category: q.filters.menuCategoryId ?? menuCategoryId)
        ]);
    return repository;
  }

  Finder verticalScrollable() => find
      .descendant(
          of: find.byKey(const PageStorageKey('store_details_scroll')),
          matching: find.byType(Scrollable))
      .first;
  Finder detailsScrollable() => find
      .descendant(
          of: find.byKey(const PageStorageKey('menu_details_scroll')),
          matching: find.byType(Scrollable))
      .first;
  Finder field(String key) => find.descendant(
      of: find.byKey(Key(key)), matching: find.byType(TextField));
  // The zero-height sliver is mounted even when the viewport omits it
  // from onstage traversal. Tests also inspect it before scrolling to it.
  final productsAnchor = find.byKey(
    const Key('menu_products_anchor'),
    skipOffstage: false,
  );

  Future<void> showProducts(WidgetTester tester) async {
    final scrollView = tester.widget<CustomScrollView>(
      find.byKey(const PageStorageKey('store_details_scroll')),
    );
    expect(productsAnchor, findsOneWidget);
    await scrollView.controller!.position.ensureVisible(
      tester.renderObject(productsAnchor),
    );
    await tester.pump();
  }

  Future<Finder> revealCategoryTab(WidgetTester tester, String label) async {
    await showProducts(tester);
    final rail = find.byKey(const PageStorageKey('menu_category_tabs'));
    final scrollable = find.descendant(
      of: rail,
      matching: find.byType(Scrollable),
    );
    final position = tester.state<ScrollableState>(scrollable).position;
    position.jumpTo(position.minScrollExtent);
    await tester.pump();
    final tab = find.descendant(of: rail, matching: find.text(label));
    await tester.scrollUntilVisible(tab, 80, scrollable: scrollable);
    await tester.pump();
    expect(tab.hitTestable(), findsOneWidget);
    return tab.hitTestable();
  }

  Future<Finder> revealProduct(WidgetTester tester) async {
    await showProducts(tester);
    final row = find.byKey(ValueKey('menu_item_$menuItemId'));
    await tester.scrollUntilVisible(row, 120, scrollable: verticalScrollable());
    await Scrollable.ensureVisible(tester.element(row), alignment: .5);
    await tester.pump();
    expect(row.hitTestable(), findsOneWidget);
    return row;
  }

  Future<void> openDetails(WidgetTester tester) async {
    final row = await revealProduct(tester);
    await tester.tap(row.hitTestable());
    await tester.pumpAndSettle();
  }

  testWidgets(
      'products succeed while categories are pending, then independent retry remains usable',
      (tester) async {
    final categories = Completer<List<MenuCategory>>();
    final repository = readyRepository()
      ..onCategories = (_) => categories.future;
    final (cubit, _) = await pumpMenu(tester, repository, settle: false);
    await tester.pump();
    expect(repository.menuQueries.length, 1);
    expect(cubit.state.products.items.single.id, menuItemId);
    categories
        .completeError(const FailureException(Failure(FailureCode.network)));
    await tester.pumpAndSettle();
    await showProducts(tester);
    expect(find.byType(MenuItemCard), findsOneWidget);
    final retry = find.byKey(
      const Key('menu_categories_retry'),
      skipOffstage: false,
    );
    expect(retry, findsOneWidget);
    await tester.ensureVisible(retry);
    await tester.pump();
    repository.onCategories = null;
    await tester.tap(retry.hitTestable());
    await tester.pumpAndSettle();
    expect(repository.menuQueries.length, 1);
    expect(repository.categoryStores.length, 2);
    expect(find.byKey(const Key('menu_categories_retry')), findsNothing);
  });

  testWidgets(
      'product error/retry/empty feedback does not reload or hide category choices',
      (tester) async {
    final repository = readyRepository();
    repository.onItems =
        (_) async => throw const FailureException(Failure(FailureCode.network));
    await pumpMenu(tester, repository);
    await showProducts(tester);
    expect(find.byKey(const Key('menu_products_error')), findsOneWidget);
    await revealCategoryTab(tester, 'Starters');
    await revealCategoryTab(tester, menuCategory().nameEn);
    repository.onItems = (_) async => menuPage();
    await tester.ensureVisible(find.byKey(const Key('menu_products_retry')));
    await tester.tap(find.byKey(const Key('menu_products_retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('menu_products_empty')), findsOneWidget);
    expect(repository.categoryStores.length, 1);
    expect(repository.menuQueries.length, 2);
    expect(tester.takeException(), isNull);
  });

  for (final reduced in [false, true]) {
    testWidgets(
        'category changes in place and reveals the persistent products anchor; reduced=$reduced',
        (tester) async {
      final next = Completer<CatalogPage<MenuItem>>();
      final repository = readyRepository();
      repository.onItems = (q) => q.filters.menuCategoryId == null
          ? Future.value(menuPage(
              items: List.generate(
                  20, (i) => menuItem(id: testCatalogId(400 + i)))))
          : next.future;
      final (cubit, _) =
          await pumpMenu(tester, repository, reducedMotion: reduced);
      final anchor = tester.element(productsAnchor);
      final choice = await revealCategoryTab(tester, menuCategory().nameEn);
      await tester.tap(choice);
      await tester.pump();
      // Apply the post-layout jump or start the ticker before advancing time.
      await tester.pump();
      if (!reduced) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(tester.element(productsAnchor), same(anchor));
      final bounds = tester.getRect(productsAnchor);
      expect(bounds.top, greaterThanOrEqualTo(0));
      expect(bounds.bottom, lessThan(844));
      expect(find.byKey(const Key('menu_products_loading')), findsOneWidget);
      expect(find.byType(StoreDetailsPage), findsOneWidget);
      expect(cubit.state.filters.menuCategoryId, menuCategoryId);
      expect(repository.menuQueries.last.pageNumber, 1);
      expect(repository.categoryStores, [storeId, storeId]);
      next.complete(menuPage(items: [menuItem()]));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  for (final locale in [const Locale('ar'), const Locale('en')]) {
    testWidgets('reopens an offscreen category at 320px and 200% text ($locale)',
        (tester) async {
      final repository = readyRepository();
      final other = menuItem(id: otherMenuItemId, category: otherMenuCategoryId);
      repository.onItems = (query) async => menuPage(
        items: [menuItem(), if (query.filters.menuCategoryId == null) other],
      );
      final (cubit, _) = await pumpMenu(tester, repository,
          locale: locale, scale: 2, size: const Size(320, 640));
      final category = menuCategory();
      final label = locale.languageCode == 'ar'
          ? category.nameAr : category.nameEn;
      final all = AppLocalizations(locale).catalog.allCategories;

      for (var visit = 0; visit < 2; visit++) {
        await tester.tap(await revealCategoryTab(tester, label));
        await tester.pumpAndSettle();
        expect(cubit.state.filters.menuCategoryId, menuCategoryId);
        expect(cubit.state.products.items.map((item) => item.id), [menuItemId]);
        expect(find.byKey(const ValueKey('menu_item_$otherMenuItemId')),
            findsNothing);

        await tester.tap(await revealCategoryTab(tester, all));
        await tester.pumpAndSettle();
        expect(cubit.state.filters.menuCategoryId, isNull);
        // Starters has display order 0, so its item comes first even though
        // the repository returned the main dish first.
        expect(
          cubit.state.products.items
              .map((item) => (item.menuCategoryId, item.id)),
          [
            (otherMenuCategoryId, otherMenuItemId),
            (menuCategoryId, menuItemId),
          ],
        );
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('tapping All cancels a category scroll queued in the same frame',
      (tester) async {
    final repository = readyRepository();
    repository.onItems = (query) async => menuPage(
          items: List.generate(
            12,
            (index) => menuItem(id: testCatalogId(500 + index)),
          ),
        );
    final (cubit, _) = await pumpMenu(tester, repository,
        size: const Size(760, 844), reducedMotion: false);
    await showProducts(tester);
    final category = find.descendant(
      of: find.byType(MenuCategoryTabs),
      matching: find.text(menuCategory().nameEn),
    ).hitTestable();
    final all = find.descendant(
      of: find.byType(MenuCategoryTabs),
      matching: find.text(
        AppLocalizations(const Locale('en')).catalog.allCategories,
      ),
    ).hitTestable();
    expect(category, findsOneWidget);
    expect(all, findsOneWidget);

    await tester.tap(category);
    await tester.tap(all);
    await tester.pumpAndSettle();

    final scroll = tester.widget<CustomScrollView>(
      find.byKey(const PageStorageKey('store_details_scroll')),
    ).controller!;
    expect(cubit.state.filters.menuCategoryId, isNull);
    expect(scroll.offset, closeTo(scroll.position.minScrollExtent, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'lazy products initially request one page and append near the end without jumping',
      (tester) async {
    final next = Completer<CatalogPage<MenuItem>>();
    final repository = readyRepository();
    repository.onItems = (q) => q.pageNumber == 1
        ? Future.value(menuPage(
            items: List.generate(20,
                (i) => menuItem(id: testCatalogId(400 + i), nameEn: 'Dish $i')),
            pages: 2,
            count: 21,
            next: true))
        : next.future;
    await pumpMenu(tester, repository);
    expect(repository.menuQueries.length, 1);
    expect(find.byType(MenuItemCard).evaluate().length, lessThan(20));
    for (var i = 0; i < 12 && repository.menuQueries.length == 1; i++) {
      await tester.drag(verticalScrollable(), const Offset(0, -600));
      await tester.pump(const Duration(milliseconds: 80));
    }
    expect(repository.menuQueries.map((q) => q.pageNumber), [1, 2]);
    final scroll = tester
        .widget<CustomScrollView>(
            find.byKey(const PageStorageKey('store_details_scroll')))
        .controller!;
    scroll.jumpTo(
        scroll.offset); // end any test gesture's residual ballistic motion
    await tester.pump();
    final offset = scroll.offset;
    expect(offset, greaterThan(0));
    next.complete(menuPage(
        items: [menuItem(id: otherMenuItemId)],
        number: 2,
        pages: 2,
        count: 21,
        previous: true));
    await tester.pumpAndSettle();
    expect(scroll.offset, closeTo(offset, 1));
    expect(repository.menuQueries.length, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'footer loading/failure and appending do not rebuild header/categories/unchanged cards',
      (tester) async {
    final next = Completer<CatalogPage<MenuItem>>();
    final repository = readyRepository();
    repository.onItems = (q) => q.pageNumber == 1
        ? Future.value(menuPage(items: [menuItem()], next: true, pages: 2))
        : next.future;
    final (cubit, _) = await pumpMenu(tester, repository,
        size: const Size(760, 1500), settle: false);
    await showProducts(tester);
    final header =
        tester.widget<StoreDetailsHeader>(find.byType(StoreDetailsHeader));
    final tabs = tester.widget<MenuCategoryTabs>(find.byType(MenuCategoryTabs));
    final card = tester.widget<MenuItemCard>(find.byType(MenuItemCard));
    final pending = cubit.loadNextPage();
    await tester.pump();
    expect(cubit.state.products.loadingMore, isTrue);
    expect(repository.menuQueries.map((query) => query.pageNumber), [1, 2]);
    next.completeError(const FailureException(Failure(FailureCode.network)));
    await pending;
    await tester.pumpAndSettle();
    expect(cubit.state.products.nextPageFailure, isNotNull);
    expect(tester.widget<MenuItemCard>(find.byType(MenuItemCard)), same(card));
    repository.onItems = (q) async => menuPage(
        items: [menuItem(id: otherMenuItemId)],
        number: q.pageNumber,
        previous: true);
    await cubit.retryNextPage();
    await tester.pumpAndSettle();
    expect(tester.widget<StoreDetailsHeader>(find.byType(StoreDetailsHeader)),
        same(header));
    expect(
        tester.widget<MenuCategoryTabs>(find.byType(MenuCategoryTabs)),
        same(tabs));
    expect(
        tester.widget<MenuItemCard>(find.byWidgetPredicate(
            (w) => w is MenuItemCard && w.item.id == menuItemId)),
        same(card));
  });

  testWidgets(
      'retained results show explicit same-page footer retry, with no automatic retry loop',
      (tester) async {
    var failed = true;
    final repository = readyRepository();
    repository.onItems = (q) async {
      if (q.pageNumber == 1)
        return menuPage(items: [menuItem()], next: true, pages: 2);
      if (failed) throw const FailureException(Failure(FailureCode.network));
      return menuPage(
          items: [menuItem(id: otherMenuItemId)], number: 2, previous: true);
    };
    await pumpMenu(tester, repository);
    await showProducts(tester);
    // The short first page reaches the prefetch threshold during layout.
    await tester.pumpAndSettle();
    expect(find.text('Nile dish'), findsOneWidget);
    final retry = find.byKey(
      const Key('pagination_retry'),
      skipOffstage: false,
    );
    await tester.ensureVisible(retry);
    await tester.pump();
    expect(find.textContaining('More products could not load'), findsOneWidget);
    expect(repository.menuQueries.map((q) => q.pageNumber), [1, 2]);
    failed = false;
    expect(retry.hitTestable(), findsOneWidget);
    await tester.tap(retry.hitTestable());
    await tester.pumpAndSettle();
    expect(repository.menuQueries.map((q) => q.pageNumber), [1, 2, 2]);
    expect(find.byKey(const Key('pagination_retry')), findsNothing);
  });

  testWidgets(
      'debounces search and applies a budget from 50 up to the highest menu price',
      (tester) async {
    final repository = readyRepository();
    repository.onItems = (query) async => menuPage(
      number: query.pageNumber,
      items: query.filters.saleOnly
          ? []
          : [menuItem(price: 175, compare: 175)],
    );
    final (cubit, _) = await pumpMenu(tester, repository);
    final filter = find.byKey(const Key('menu_filters_button'));
    await tester.ensureVisible(filter);
    await tester.tap(filter);
    await tester.pumpAndSettle();

    await tester.enterText(field('menu_search'), '  rice bowl  ');
    await tester.pump(const Duration(milliseconds: 349));
    expect(cubit.state.filters.search, isNull);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();
    expect(cubit.state.filters.search, 'rice bowl');

    await tester.tap(find.byKey(const Key('menu_price_range')));
    await tester.pumpAndSettle();
    final slider = tester.widget<Semantics>(find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.slider == true,
    ));
    final copy = AppLocalizations(const Locale('en')).catalog;
    expect(slider.properties.value, copy.grouped(175));
    expect(slider.properties.decreasedValue, copy.grouped(100));
    expect(slider.properties.onDecrease, isNotNull);
    expect(slider.properties.onIncrease, isNull);
    await tester.tap(find.byKey(const Key('price_range_apply')));
    await tester.pumpAndSettle();
    expect(cubit.state.filters.minPrice, 50);
    expect(cubit.state.filters.maxPrice, 175);
    expect(repository.menuQueries.any((query) =>
        query.filters.search == 'rice bowl' &&
        query.filters.minPrice == 50 &&
        query.filters.maxPrice == 175), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'cancelling the details sheet discards the draft choices',
      (tester) async {
    final repository = readyRepository();
    final anotherOption = testCatalogId(202);
    repository.onItems = (_) async => menuPage(items: [
          menuItem(soldByWeight: true, options: [
            const MenuItemOption(
                id: optionId, nameAr: 'عادي', nameEn: 'Regular', price: 25),
            MenuItemOption(
                id: anotherOption, nameAr: 'كبير', nameEn: 'Large', price: 40)
          ], addons: [
            const MenuItemAddon(
                id: optionId, nameAr: 'جبن', nameEn: 'Cheese', price: 4),
            const MenuItemAddon(
                id: addonId,
                nameAr: 'صلصة',
                nameEn: 'Sauce',
                price: 2,
                imageUrl: 'invalid')
          ])
        ]);
    await pumpMenu(tester, repository);
    await openDetails(tester);
    await tester.scrollUntilVisible(
        find.byKey(ValueKey('menu_option_$optionId')), 200,
        scrollable: detailsScrollable());
    await tester.tap(find.byKey(ValueKey('menu_option_$optionId')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
        find.byKey(ValueKey('menu_addon_$optionId')), 200,
        scrollable: detailsScrollable());
    await tester.tap(find.byKey(ValueKey('menu_addon_$optionId')));
    await tester.pumpAndSettle();
    final addon = find.byKey(ValueKey('menu_addon_$optionId'));
    expect(choiceSelected(tester, addon), isTrue);

    final large = find.byKey(ValueKey('menu_option_$anotherOption'));
    await tester.ensureVisible(large);
    await tester.tap(large);
    await tester.pumpAndSettle();
    expect(choiceSelected(tester, large), isTrue);
    expect(choiceSelected(tester, find.byKey(ValueKey('menu_option_$optionId'))),
        isFalse);

    await tester.tap(find.byKey(const Key('menu_details_close')));
    await tester.pumpAndSettle();
    await openDetails(tester);
    await tester.scrollUntilVisible(addon, 150, scrollable: detailsScrollable());
    expect(choiceSelected(tester, addon), isFalse);
    await tester.tap(find.byKey(const Key('menu_details_close')));
    await tester.pumpAndSettle();
    expect(repository.menuQueries.length, 1);
    expect(repository.categoryStores.length, 1);
    expect(tester.takeException(), isNull);
  });

  for (final locale in [const Locale('ar'), const Locale('en')]) {
    for (final dark in [false, true]) {
      testWidgets(
          '${locale.languageCode} ${dark ? 'dark' : 'light'} menu/details at 320px and 200% text',
          (tester) async {
        final repository = readyRepository();
        repository.onItems = (_) async => menuPage(items: [
              menuItem(soldByWeight: true, weight: .75, options: const [
                MenuItemOption(
                    id: optionId,
                    nameAr: 'خيار طويل لاختبار حجم الخط واتجاه العرض',
                    nameEn: 'An option with a long localized label',
                    price: 25.5)
              ], addons: const [
                MenuItemAddon(
                    id: addonId,
                    nameAr: 'إضافة اختيارية مع صورة غير متاحة',
                    nameEn: 'An optional addon with unavailable artwork',
                    price: 4,
                    imageUrl: 'invalid')
              ])
            ]);
        await pumpMenu(tester, repository,
            locale: locale, dark: dark, scale: 2, size: const Size(320, 568));
        final copy = AppLocalizations(locale).catalog;
        final row = await revealProduct(tester);
        final cardPrices = find.descendant(
          of: row,
          matching: find.byType(MenuItemPrice),
        );
        final oldPrice = find.descendant(
          of: cardPrices,
          matching: find.text(copy.money(30)),
        );
        expect(tester.widget<Text>(oldPrice).style?.decoration,
            TextDecoration.lineThrough);
        await tester.tap(row.hitTestable());
        await tester.pumpAndSettle();

        final sheet = find.byType(MenuItemDetailsSheet);
        expect(
          Directionality.of(tester.element(sheet)),
          locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        );
        final price = find.descendant(
          of: sheet,
          matching: find.text(copy.money(25.5)),
        );
        expect(price.hitTestable(), findsOneWidget);
        expect(find.byKey(const Key('menu_add_to_cart')).hitTestable(),
            findsOneWidget);
        final weight = find.descendant(
            of: sheet,
            matching: find.text('${copy.weight}: ${copy.number(.75)}'));
        await tester.scrollUntilVisible(weight, 150,
            scrollable: detailsScrollable());
        expect(weight, findsOneWidget);
        await tester.scrollUntilVisible(
            find.byKey(ValueKey('menu_addon_$addonId')), 150,
            scrollable: detailsScrollable());
        expect(
            choiceSelected(tester, find.byKey(ValueKey('menu_addon_$addonId'))),
            isFalse);
        final scheme =
            Theme.of(tester.element(sheet)).extension<AppSemanticColors>()!;
        expect(scheme.primary, const Color(0xFF7B1E28));
        expect(scheme.background,
            dark ? AppSemanticColors.dark.background : const Color(0xFFF6F1E7));
        expect(find.text(menuItemId), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
      'an open details sheet updates locale/theme without losing chosen IDs or refetching',
      (tester) async {
    final repository = readyRepository();
    repository.onItems = (_) async => menuPage(items: [
          menuItem(options: const [
            MenuItemOption(
                id: optionId, nameAr: 'عادي', nameEn: 'Regular', price: 25.5)
          ])
        ]);
    final (_, app) = await pumpMenu(tester, repository);
    await openDetails(tester);
    final option = find.byKey(ValueKey('menu_option_$optionId'));
    await tester.scrollUntilVisible(option, 150,
        scrollable: detailsScrollable());
    await tester.tap(option);
    await tester.pumpAndSettle();
    app.currentState!.switchLocaleAndTheme();
    await tester.pumpAndSettle();
    final sheet = find.byType(MenuItemDetailsSheet);
    expect(Directionality.of(tester.element(sheet)), TextDirection.rtl);
    expect(choiceSelected(tester, option), isTrue);
    expect(find.text('عادي'), findsOneWidget);
    final surface = tester.widget<Material>(
        find.descendant(of: option, matching: find.byType(Material)).first);
    expect(surface.color, AppSemanticColors.dark.primary.withValues(alpha: .07));
    expect(repository.menuQueries.length, 1);
    expect(repository.categoryStores.length, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'locale/theme changes preserve selected category, filters and loaded pages without refetch',
      (tester) async {
    final repository = readyRepository();
    repository.onItems = (q) async => menuPage(
        number: q.pageNumber,
        items: [
          menuItem(
              id: q.pageNumber == 1 ? menuItemId : otherMenuItemId,
              category: q.filters.menuCategoryId ?? menuCategoryId)
        ],
        pages: 2,
        count: 2,
        next: q.pageNumber == 1,
        previous: q.pageNumber == 2);
    final (cubit, app) = await pumpMenu(tester, repository);
    await cubit.selectCategory(menuCategoryId);
    await cubit.search('dish');
    await cubit.loadNextPage();
    await tester.pumpAndSettle();
    final calls = repository.menuQueries.length;
    app.currentState!.switchLocaleAndTheme();
    await tester.pumpAndSettle();
    await showProducts(tester);
    expect(cubit.state.products.items.length, 2);
    expect(cubit.state.products.pageNumber, 2);
    expect(cubit.state.filters.menuCategoryId, menuCategoryId);
    expect(cubit.state.filters.search, 'dish');
    expect(find.text('طبق النيل'), findsWidgets);
    expect(repository.menuQueries.length, calls);
    expect(repository.categoryStores.length, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('disposing the page cancels a pending search debounce',
      (tester) async {
    final repository = readyRepository();
    final (cubit, _) = await pumpMenu(tester, repository);
    final filter = find.byKey(const Key('menu_filters_button'));
    await tester.ensureVisible(filter);
    await tester.pump();
    await tester.tap(filter.hitTestable());
    await tester.pumpAndSettle();
    await tester.ensureVisible(field('menu_search'));
    await tester.enterText(field('menu_search'), 'pending');
    await tester.pumpWidget(const SizedBox.shrink());
    await cubit.close();
    await tester.pump(const Duration(milliseconds: 400));
    expect(repository.menuQueries.length, 1);
    expect(tester.takeException(), isNull);
  });
}

class _TestApp extends StatefulWidget {
  const _TestApp(
      {required this.initialLocale,
      required this.initialDark,
      required this.scale,
      required this.reducedMotion,
      super.key});
  final Locale initialLocale;
  final bool initialDark;
  final double scale;
  final bool reducedMotion;
  @override
  State<_TestApp> createState() => _TestAppState();
}

class _TestAppState extends State<_TestApp> {
  late Locale locale = widget.initialLocale;
  late bool dark = widget.initialDark;
  void switchLocaleAndTheme() => setState(() {
        locale = const Locale('ar');
        dark = true;
      });
  @override
  Widget build(BuildContext context) => MaterialApp(
        locale: locale,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(widget.scale),
                disableAnimations: widget.reducedMotion,
                accessibleNavigation: widget.reducedMotion),
            child: child!),
        home: StoreDetailsPage(store: store()),
      );
}

extension on FakeMenuRepository {
  Iterable<MenuItemQuery> get menuQueries =>
      queries.where((query) => !query.filters.saleOnly);
}

bool? choiceSelected(WidgetTester tester, Finder choice) {
  final selection = find.descendant(
    of: choice,
    matching: find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.selected != null,
    ),
  );
  return tester.widget<Semantics>(selection).properties.selected;
}
