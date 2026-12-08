import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/storage/secure_storage_service.dart';
import 'package:luqma_app/features/catalog/domain/entities/store.dart';
import 'package:luqma_app/features/home/domain/usecases/get_all_main_categories_use_case.dart';
import 'package:luqma_app/features/home/presentation/cubit/home_cubit.dart';
import 'package:luqma_app/features/home/presentation/pages/home_page.dart';
import 'package:luqma_app/features/home/presentation/pages/home_store_search_page.dart';

import '../../../support/responsive_sweep.dart';
import '../support/main_category_fixtures.dart';
import '../support/store_fixtures.dart';

const _longStore = Store(
  id: 'store-2',
  nameAr: 'مطعم الأصالة للمأكولات الشرقية والمشويات الطازجة',
  nameEn: 'The Authentic Oriental Grill and Fresh Seafood House',
  mainCategoryId: mainCategoryId,
  isActive: true,
  isOpenNow: false,
  address: 'Sohag, El Gomhoreya Street, next to the central station',
  mainCategoryNameAr: 'مطاعم',
  mainCategoryNameEn: 'Restaurants',
);

Future<void> _pumpHome(WidgetTester tester, Locale locale, double scale) async {
  final stores = HomeStoreDependencies(stores: [testStore, _longStore]);
  final categories = FakeMainCategoryRepository(categories: [
    homeCategory(),
    homeCategory(
        id: 'c2',
        nameAr: 'حلويات ومخبوزات شرقية',
        nameEn: 'Desserts and oriental bakeries',
        displayOrder: 2),
  ]);
  await tester.pumpWidget(BlocProvider<HomeCubit>(
    create: (_) => HomeCubit(
      secureStorageService: _Storage(),
      getAllMainCategoriesUseCase: GetAllMainCategoriesUseCase(categories),
      getStoresUseCase: stores.useCase,
      catalogPaging: stores.paging,
    ),
    child: sweepApp(locale: locale, scale: scale, home: const HomePage()),
  ));
  await tester.pumpAndSettle();
  // Sanity: the long-content fixtures actually render.
  await tester.scrollUntilVisible(
    find.textContaining(locale.languageCode == 'ar' ? 'الأصالة' : 'Authentic'),
    200,
    scrollable: find.byType(Scrollable).first,
  );
}

void main() {
  responsiveSweep('home', _pumpHome);

  responsiveSweep('home store search', (tester, locale, scale) async {
    await _pumpHome(tester, locale, scale);
    expect(tester.takeException(), isNull);
    await tester.enterText(find.byType(TextFormField).first, 'grill');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.byType(HomeStoreSearchPage), findsOneWidget);
  });
}

class _Storage extends SecureStorageService {
  _Storage() : super(const FlutterSecureStorage());

  @override
  Future<String?> getUserName() async => 'Abdelrahman Mohamed Elsayed';
}
