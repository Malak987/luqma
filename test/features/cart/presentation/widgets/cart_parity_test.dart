import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/core/theme/app_theme.dart';
import 'package:luqma_app/features/cart/domain/entities/cart_line.dart';
import 'package:luqma_app/features/cart/domain/entities/cart_update_result.dart';
import 'package:luqma_app/features/cart/domain/usecases/add_to_cart_use_case.dart';
import 'package:luqma_app/features/cart/domain/usecases/clear_cart_use_case.dart';
import 'package:luqma_app/features/cart/domain/usecases/get_my_cart_use_case.dart';
import 'package:luqma_app/features/cart/domain/usecases/update_to_cart_use_case.dart';
import 'package:luqma_app/features/cart/presentation/cubit/cart_cubit.dart';
import 'package:luqma_app/features/cart/presentation/cubit/cart_state.dart';
import 'package:luqma_app/features/cart/presentation/pages/cart_page.dart';
import 'package:luqma_app/features/favorites/presentation/cubit/favorites_state.dart';
import 'package:luqma_app/features/favorites/presentation/pages/favorites_page.dart';
import '../../support/cart_fixtures.dart';

Future<void> _chooseLineAction(WidgetTester tester, String id, String action) async {
  final menu = find.byKey(Key('cart_more_$id'));
  final list = find.descendant(
    of: find.byType(CartPage),
    matching: find.byType(Scrollable),
  ).first;
  await tester.scrollUntilVisible(menu, 100, scrollable: list);
  await Scrollable.ensureVisible(tester.element(menu), alignment: 0.5);
  await tester.pump();
  expect(menu.hitTestable(), findsOneWidget);
  await tester.tap(menu.hitTestable());
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
  final item = find.byKey(Key('cart_${action}_$id')).hitTestable();
  expect(item, findsOneWidget);
  await tester.tap(item);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

void main() {
  for (final locale in [const Locale('ar'), const Locale('en')]) {
    for (final dark in [false, true]) {
      testWidgets('empty cart and favorites browse action $locale dark=$dark',
          (tester) async {
        var browses = 0;
        Future<void> noop() async {}
        Widget app(Widget child) => MaterialApp(
              locale: locale,
              theme: dark ? AppTheme.dark : AppTheme.light,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(body: child),
            );
        await tester.pumpWidget(app(CartPageContent(
          state: const CartState(status: CartStatus.empty),
          onRetry: noop,
          onBrowseRestaurants: () => browses++,
        )));
        await tester.tap(find.byKey(const Key('cart_browse_restaurants')));
        await tester.pumpWidget(app(FavoritesPageContent(
          state: const FavoritesState(status: FavoritesStatus.empty),
          onRetry: noop,
          onLoadMore: noop,
          onRetryMore: noop,
          onBrowseRestaurants: () => browses++,
        )));
        await tester.tap(find.byKey(const Key('favorites_browse_restaurants')));
        expect(browses, 2);
        expect(tester.takeException(), isNull);
      });
    }
  }
  testWidgets('remove targets one exact configuration and preserves the other',
      (tester) async {
    final first = cartLine(quantity: 2, addons: const [
      CartLineAddon(id: cartAddonId, nameAr: 'أرز', nameEn: 'Rice', price: 5),
    ]);
    final second = cartLine(
        id: otherCartLineId, menuItemOptionId: otherCartOptionId, quantity: 3);
    final waiting = Completer<CartUpdateResult>();
    final repo = FakeCartRepository()
      ..currentCart = cart(items: [first, second])
      ..onUpdate = (_) => waiting.future;
    final cubit = CartCubit(
        addToCartUseCase: AddToCartUseCase(repo),
        updateToCartUseCase: UpdateToCartUseCase(repo),
        clearCartUseCase: ClearCartUseCase(repo),
        getMyCartUseCase: GetMyCartUseCase(repo));
    await cubit.load();
    addTearDown(cubit.close);
    await tester.pumpWidget(BlocProvider<CartCubit>.value(
        value: cubit,
        child: MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const CartPage(),
        )));
    await _chooseLineAction(tester, first.id, 'remove');
    expect(repo.lastUpdate?.menuItemId, first.menuItemId);
    expect(repo.lastUpdate?.menuItemOptionId, first.menuItemOptionId);
    expect(repo.lastUpdate?.addonIds, [cartAddonId]);
    expect(repo.lastUpdate?.quantity, 0);
    expect(cubit.state.items.any((line) => line.id == second.id), isTrue);
    repo.currentCart = cart(items: [second]);
    waiting.complete(const CartUpdateResult(isRemoved: true));
    await tester.pump();
    await tester.pump(CartCubit.reconcileDelay);
    expect(cubit.state.items.map((line) => line.id), [second.id]);
    expect(repo.clearCalls, 0);
    expect(tester.takeException(), isNull);
  });
  testWidgets('edit quantity preserves a configured line identity',
      (tester) async {
    final first = cartLine(quantity: 2, addons: const [
      CartLineAddon(id: cartAddonId, nameAr: 'أرز', nameEn: 'Rice', price: 5),
    ]);
    final repo = FakeCartRepository()..currentCart = cart(items: [first]);
    final cubit = CartCubit(
        addToCartUseCase: AddToCartUseCase(repo),
        updateToCartUseCase: UpdateToCartUseCase(repo),
        clearCartUseCase: ClearCartUseCase(repo),
        getMyCartUseCase: GetMyCartUseCase(repo));
    await cubit.load();
    addTearDown(cubit.close);
    await tester.pumpWidget(BlocProvider<CartCubit>.value(
        value: cubit,
        child: MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const CartPage(),
        )));
    await _chooseLineAction(tester, first.id, 'edit');
    expect(find.textContaining('Rice'), findsWidgets);
    final modal = find.byType(BottomSheet);
    final increase = find.descendant(
        of: modal,
        matching: find.byKey(const Key('cart_step_increase')));
    await tester.tap(increase);
    await tester.tap(find.byKey(const Key('cart_edit_save')));
    await tester.pumpAndSettle();
    expect(repo.lastUpdate?.menuItemOptionId, cartOptionId);
    expect(repo.lastUpdate?.addonIds, [cartAddonId]);
    expect(repo.lastUpdate?.quantity, 3);
    repo.currentCart = cart(items: [cartLine(quantity: 3, addons: first.addons)]);
    await tester.pump(CartCubit.reconcileDelay);
    expect(repo.clearCalls, 0);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'stale editor rejects a recreated line with the same configuration',
      (tester) async {
    final first = cartLine(quantity: 2);
    final repo = FakeCartRepository()..currentCart = cart(items: [first]);
    final cubit = CartCubit(
        addToCartUseCase: AddToCartUseCase(repo),
        updateToCartUseCase: UpdateToCartUseCase(repo),
        clearCartUseCase: ClearCartUseCase(repo),
        getMyCartUseCase: GetMyCartUseCase(repo));
    await cubit.load();
    addTearDown(cubit.close);
    await tester.pumpWidget(BlocProvider<CartCubit>.value(
        value: cubit,
        child: MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const CartPage())));
    await _chooseLineAction(tester, first.id, 'edit');
    final increase = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byKey(const Key('cart_step_increase')));
    await tester.tap(increase);
    repo.currentCart =
        cart(items: [cartLine(id: otherCartLineId, quantity: 2)]);
    await cubit.refresh(force: true);
    await tester.pump();
    await tester.tap(find.byKey(const Key('cart_edit_save')));
    await tester.pumpAndSettle();
    expect(repo.lastUpdate, isNull);
    expect(find.text(AppLocalizations(const Locale('en')).cart.lineChanged),
        findsOneWidget);
  });
  for (final locale in [const Locale('ar'), const Locale('en')]) {
    for (final dark in [false, true]) {
      testWidgets(
          'quantity editor fits 320px with large text $locale dark=$dark',
          (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 640));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final line = cartLine(quantity: 2, addons: const [
          CartLineAddon(
              id: cartAddonId,
              nameAr: 'إضافة طويلة لاختبار العربية',
              nameEn: 'A long optional addition',
              price: 5),
        ]);
        final repo = FakeCartRepository()..currentCart = cart(items: [line]);
        final cubit = CartCubit(
            addToCartUseCase: AddToCartUseCase(repo),
            updateToCartUseCase: UpdateToCartUseCase(repo),
            clearCartUseCase: ClearCartUseCase(repo),
            getMyCartUseCase: GetMyCartUseCase(repo));
        await cubit.load();
        addTearDown(cubit.close);
        await tester.pumpWidget(BlocProvider<CartCubit>.value(
            value: cubit,
            child: MaterialApp(
              theme: dark ? AppTheme.dark : AppTheme.light,
              locale: locale,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                      textScaler: const TextScaler.linear(2),
                      disableAnimations: true),
                  child: child!),
              home: const CartPage(),
            )));
        await tester.pumpAndSettle();
        await _chooseLineAction(tester, line.id, 'edit');
        final sheet = find.byType(BottomSheet);
        final save = find.descendant(
          of: sheet, matching: find.byKey(const Key('cart_edit_save')),
        );
        final increase = find.descendant(
          of: sheet, matching: find.byKey(const Key('cart_step_increase')),
        );
        expect(save.hitTestable(), findsOneWidget);
        await tester.ensureVisible(increase);
        await tester.pumpAndSettle();
        await tester.tap(increase.hitTestable());
        await tester.pumpAndSettle();
        await tester.tap(save.hitTestable());
        await tester.pump();
        expect(repo.lastUpdate?.quantity, 3);
        repo.currentCart = cart(items: [line.copyWith(
          quantity: 3, lineTotal: line.lineTotal / line.quantity * 3,
        )]);
        await tester.pump(CartCubit.reconcileDelay);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
