import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/di/service_locator.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/core/routing/catalog_route_arguments.dart';
import 'package:luqma_app/core/theme/app_theme.dart';
import 'package:luqma_app/features/catalog/domain/entities/menu_item.dart';
import 'package:luqma_app/features/catalog/domain/queries/catalog_paging.dart';
import 'package:luqma_app/features/catalog/domain/usecases/get_active_cuisines_use_case.dart';
import 'package:luqma_app/features/catalog/domain/usecases/get_active_menu_categories_use_case.dart';
import 'package:luqma_app/features/catalog/domain/usecases/get_menu_items_use_case.dart';
import 'package:luqma_app/features/catalog/domain/usecases/get_stores_use_case.dart';
import 'package:luqma_app/features/catalog/domain/usecases/has_store_offers_use_case.dart';
import 'package:luqma_app/features/catalog/presentation/cubit/store_discovery_cubit.dart';
import 'package:luqma_app/features/catalog/presentation/cubit/store_menu_cubit.dart';
import 'package:luqma_app/features/catalog/presentation/cubit/store_offers_cubit.dart';
import 'package:luqma_app/features/catalog/presentation/pages/store_details_page.dart';
import 'package:luqma_app/features/catalog/presentation/pages/store_discovery_page.dart';
import 'package:luqma_app/features/catalog/presentation/pages/store_info_page.dart';
import 'package:luqma_app/features/catalog/presentation/widgets/menu_item_details_sheet.dart';

import '../support/cart_test_provider.dart';
import '../support/menu_fixtures.dart';

const sizes = <Size>[
  Size(320, 640),
  Size(360, 720),
  Size(390, 780),
  Size(430, 860),
  Size(600, 1200),
  Size(768, 1024),
  Size(1024, 1366),
  Size(800, 360),
];
const scales = <double>[0.8, 1.0, 1.3, 2.0];
const locales = <Locale>[Locale('ar'), Locale('en')];

Widget app(Locale locale, double scale, Widget home) => MaterialApp(
      locale: locale,
      theme: AppTheme.light,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: home,
    );

final richStore = store(
  nameEn: 'Nile Kitchen with a really long store name for testing',
  nameAr: 'مطعم النيل مع اسم مطعم طويل جدا لاختبار العرض',
  phoneNumber: '+20 100 000 0000',
  address: 'Very long street address, Sohag Governorate, Egypt',
  descriptionEn: 'A long store description ' * 4,
  descriptionAr: 'وصف طويل للمتجر ' * 4,
  averageRating: 4.8,
  ratingsCount: 1200,
  distanceKm: 12.5,
  deliveryTimeMinutes: 45,
  deliveryFee: 15,
  openTime: '09:00',
  closeTime: '23:00',
  categoryNameEn: 'Restaurants',
  categoryNameAr: 'مطاعم',
);

MenuItem richItem([String id = menuItemId]) => menuItem(
      id: id,
      nameEn: 'Grilled chicken platter with extra long name',
      nameAr: 'طبق دجاج مشوي مع اسم طويل جدا',
      price: 1250.75,
      compare: 1500,
      options: const [
        MenuItemOption(
            id: optionId,
            nameAr: 'حجم كبير جدا',
            nameEn: 'Extra large size',
            price: 20),
        MenuItemOption(
            id: '$optionId-2', nameAr: 'صغير', nameEn: 'Small', price: 0),
      ],
      addons: const [
        MenuItemAddon(
            id: addonId,
            nameAr: 'جبنة إضافية مع صوص',
            nameEn: 'Extra cheese with sauce',
            price: 12.5),
      ],
    );

Widget withMenu(Widget child) {
  final repository = FakeMenuRepository()
    ..categories = [menuCategory()]
    ..onItems = (query) async => query.filters.saleOnly
        ? menuPage()
        : menuPage(items: [richItem(), richItem(otherMenuItemId)], count: 2);
  return withTestCart(BlocProvider<StoreMenuCubit>(
    create: (_) => StoreMenuCubit(
        storeId: storeId,
        getCategories: GetActiveMenuCategoriesUseCase(repository),
        getItems: GetMenuItemsUseCase(repository),
        paging: const CatalogPaging()),
    child: child,
  ));
}

void sweep(
    String name, Future<void> Function(WidgetTester, Locale, double) body) {
  for (final locale in locales) {
    for (final scale in scales) {
      for (final size in sizes) {
        testWidgets(
            '$name ${locale.languageCode} ${size.width.toInt()}x${size.height.toInt()} x$scale',
            (tester) async {
          await tester.binding.setSurfaceSize(size);
          addTearDown(() => tester.binding.setSurfaceSize(null));
          await body(tester, locale, scale);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}

void main() {
  sweep('store details', (tester, locale, scale) async {
    await tester.pumpWidget(
        app(locale, scale, withMenu(StoreDetailsPage(store: richStore))));
    await tester.pumpAndSettle();
    expect(
        find.text(
            locale.languageCode == 'ar' ? richStore.nameAr : richStore.nameEn),
        findsWidgets);
  });

  sweep('store info', (tester, locale, scale) async {
    await tester
        .pumpWidget(app(locale, scale, StoreInfoPage(store: richStore)));
    await tester.pumpAndSettle();
  });

  sweep('product details sheet', (tester, locale, scale) async {
    await tester.pumpWidget(app(locale, scale,
        withTestCart(Scaffold(body: MenuItemDetailsSheet(item: richItem())))));
    await tester.pumpAndSettle();
  });

  sweep('store discovery', (tester, locale, scale) async {
    sl.registerFactory<StoreOffersCubit>(() => StoreOffersCubit(
          hasOffers:
              HasStoreOffersUseCase(GetMenuItemsUseCase(FakeMenuRepository())),
          paging: const CatalogPaging(),
        ));
    final repository = FakeDiscoveryRepository()
      ..cuisines = [
        cuisine(),
        cuisine(
            id: otherCuisineId,
            nameAr: 'مصري تقليدي',
            nameEn: 'Traditional Egyptian')
      ]
      ..onStores = (_) async => storePage(items: [richStore]);
    final cubit = StoreDiscoveryCubit(
        mainCategoryId: categoryId,
        getActiveCuisines: GetActiveCuisinesUseCase(repository),
        getStores: GetStoresUseCase(repository),
        paging: const CatalogPaging());
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await cubit.close();
      await sl.reset();
    });
    await tester.pumpWidget(withTestCart(BlocProvider.value(
      value: cubit,
      child: app(
          locale,
          scale,
          const StoreDiscoveryPage(
              arguments: StoreDiscoveryArguments(
                  mainCategoryId: categoryId,
                  nameAr: 'مطاعم',
                  nameEn: 'Restaurants'))),
    )));
    await tester.pumpAndSettle();
    expect(
        find.text(
            locale.languageCode == 'ar' ? richStore.nameAr : richStore.nameEn,
            skipOffstage: false),
        findsWidgets);
  });
}
