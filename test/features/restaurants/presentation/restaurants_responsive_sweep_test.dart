import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/di/service_locator.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/core/storage/secure_storage_service.dart';
import 'package:luqma_app/core/theme/app_theme.dart';
import 'package:luqma_app/features/catalog/domain/queries/catalog_paging.dart';
import 'package:luqma_app/features/catalog/domain/usecases/get_active_cuisines_use_case.dart';
import 'package:luqma_app/features/catalog/domain/usecases/get_menu_items_use_case.dart';
import 'package:luqma_app/features/catalog/domain/usecases/get_stores_use_case.dart';
import 'package:luqma_app/features/catalog/domain/usecases/has_store_offers_use_case.dart';
import 'package:luqma_app/features/catalog/presentation/cubit/store_discovery_cubit.dart';
import 'package:luqma_app/features/catalog/presentation/cubit/store_offers_cubit.dart';
import 'package:luqma_app/features/catalog/presentation/widgets/store_discovery_view.dart';
import 'package:luqma_app/features/home/domain/entities/home_category.dart';
import 'package:luqma_app/features/home/domain/usecases/get_all_main_categories_use_case.dart';
import 'package:luqma_app/features/home/presentation/cubit/home_cubit.dart';
import 'package:luqma_app/features/restaurants/presentation/pages/restaurants_tab.dart';

import '../../catalog/support/cart_test_provider.dart';
import '../../catalog/support/menu_fixtures.dart' as catalog;
import '../../home/support/main_category_fixtures.dart';
import '../../home/support/store_fixtures.dart';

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

void main() {
  for (final locale in const [Locale('ar'), Locale('en')]) {
    for (final scale in scales) {
      for (final size in sizes) {
        final label =
            '${locale.languageCode} ${size.width.toInt()}x${size.height.toInt()} x$scale';
        for (final failing in [false, true]) {
          testWidgets(
              'restaurants tab ${failing ? 'error' : 'unsupported'} $label',
              (tester) async {
            await tester.binding.setSurfaceSize(size);
            addTearDown(() => tester.binding.setSurfaceSize(null));
            final categories = FakeMainCategoryRepository(
              categories: <HomeCategory>[
                homeCategory(nameAr: 'مأكولات بحرية', nameEn: 'Seafood'),
              ],
              exception: failing ? Exception('x') : null,
            );
            final stores = HomeStoreDependencies();
            final cubit = HomeCubit(
              secureStorageService: _Storage(),
              getAllMainCategoriesUseCase:
                  GetAllMainCategoriesUseCase(categories),
              getStoresUseCase: stores.useCase,
              catalogPaging: stores.paging,
            );
            addTearDown(cubit.close);
            await cubit.loadCategories();
            await tester.pumpWidget(app(
                locale,
                scale,
                BlocProvider<HomeCubit>.value(
                    value: cubit, child: const RestaurantsTab())));
            await tester.pump();
            expect(tester.takeException(), isNull);
          });
        }

        testWidgets('restaurants discovery view $label', (tester) async {
          await tester.binding.setSurfaceSize(size);
          addTearDown(() => tester.binding.setSurfaceSize(null));
          sl.registerFactory<StoreOffersCubit>(() => StoreOffersCubit(
                hasOffers: HasStoreOffersUseCase(
                    GetMenuItemsUseCase(catalog.FakeMenuRepository())),
                paging: const CatalogPaging(),
              ));
          final repository = catalog.FakeDiscoveryRepository()
            ..cuisines = [catalog.cuisine()]
            ..onStores = (_) async => catalog.storePage(items: [
                  catalog.store(
                      nameEn: 'A restaurant with a very long display name',
                      nameAr: 'مطعم باسم طويل جدا لاختبار العرض',
                      averageRating: 4.5,
                      ratingsCount: 999,
                      deliveryTimeMinutes: 40,
                      deliveryFee: 10,
                      distanceKm: 3.2),
                ]);
          final cubit = StoreDiscoveryCubit(
              mainCategoryId: catalog.categoryId,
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
            child: Builder(builder: (context) {
              return app(locale, scale, Builder(builder: (context) {
                final copy = AppLocalizations.of(context).catalog;
                return StoreDiscoveryView(
                  title: copy.restaurants,
                  searchHint: copy.searchRestaurants,
                  sectionTitle: copy.suggestedRestaurants,
                  sectionHint: copy.suggestedRestaurantsHint,
                );
              }));
            }),
          )));
          await cubit.load();
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}

class _Storage extends SecureStorageService {
  _Storage() : super(const FlutterSecureStorage());

  @override
  Future<String?> getUserName() async => 'Tester';
}
