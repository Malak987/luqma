import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/core/theme/app_theme.dart';
import 'package:luqma_app/features/catalog/domain/queries/catalog_paging.dart';
import 'package:luqma_app/features/catalog/domain/usecases/get_active_menu_categories_use_case.dart';
import 'package:luqma_app/features/catalog/domain/usecases/get_menu_items_use_case.dart';
import 'package:luqma_app/features/catalog/presentation/cubit/store_menu_cubit.dart';
import 'package:luqma_app/features/catalog/presentation/widgets/store_offers.dart';

import '../../support/menu_fixtures.dart';

void main() {
  for (final locale in [const Locale('ar'), const Locale('en')]) {
    testWidgets('offer tiles fit the price and compare price at 320px ($locale)',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final item = menuItem(
        nameAr: 'عرض فراخ بروست عائلي مع بطاطس',
        nameEn: 'Family broasted chicken offer with fries',
        price: 149.5, compare: 300,
      );
      final repository = FakeMenuRepository()
        ..onItems = (query) async => menuPage(items: [item]);
      final cubit = StoreMenuCubit(
        storeId: storeId,
        getCategories: GetActiveMenuCategoriesUseCase(repository),
        getItems: GetMenuItemsUseCase(repository),
        paging: const CatalogPaging(),
      );
      addTearDown(cubit.close);
      await tester.pumpWidget(BlocProvider.value(
        value: cubit,
        child: MaterialApp(
          locale: locale,
          theme: AppTheme.light,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: StoreOffers(onOpenItem: (_) {}, onViewAll: () {}),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      final copy = AppLocalizations(locale).catalog;
      expect(find.text(copy.money(item.price)), findsOneWidget);
      expect(find.text(copy.money(item.compareAtPrice!)), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
