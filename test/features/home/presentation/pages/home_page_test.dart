import 'package:luqma_app/features/home/presentation/pages/home_store_search_page.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/core/routing/app_routes.dart';
import 'package:luqma_app/core/storage/secure_storage_service.dart';
import 'package:luqma_app/core/theme/app_theme.dart';
import 'package:luqma_app/core/widgets/app_logo.dart';
import 'package:luqma_app/features/catalog/domain/entities/store.dart';
import 'package:luqma_app/features/home/domain/entities/home_category.dart';
import 'package:luqma_app/features/authentication/presentation/cubit/auth_session_cubit.dart';
import 'package:luqma_app/features/home/domain/usecases/get_all_main_categories_use_case.dart';
import 'package:luqma_app/features/home/presentation/cubit/home_cubit.dart';
import 'package:luqma_app/features/home/presentation/pages/home_page.dart';

import '../../support/main_category_fixtures.dart';
import '../../support/store_fixtures.dart';

void main() {
  Future<_FakeSecureStorageService> pumpHome(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    String? userName = 'Malak',
    bool failRead = false,
    Locale locale = const Locale('en'),
    ThemeData? theme,
    FakeMainCategoryRepository? categoryRepository,
    HomeStoreDependencies? storeDependencies,
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final storage = _FakeSecureStorageService(
      userName: userName,
      failRead: failRead,
    );
    final categories = categoryRepository ?? FakeMainCategoryRepository();
    final stores = storeDependencies ?? HomeStoreDependencies();

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: <BlocProvider<dynamic>>[
          BlocProvider<HomeCubit>(
            create: (_) => HomeCubit(
              secureStorageService: storage,
              getAllMainCategoriesUseCase:
                  GetAllMainCategoriesUseCase(categories),
              getStoresUseCase: stores.useCase,
              catalogPaging: stores.paging,
            ),
          ),
        ],
        child: MaterialApp(
          theme: theme ?? AppTheme.light,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          routes: {
            AppRoutes.myOrders: (_) => const Scaffold(body: Text('Orders destination')),
          },
          home: const HomePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    return storage;
  }

  testWidgets('opens My Orders from the header', (tester) async {
    await pumpHome(tester);
    await tester.tap(find.byKey(const Key('home_app_bar_orders')));
    await tester.pumpAndSettle();
    expect(find.text('Orders destination'), findsOneWidget);
  });

  testWidgets('renders the brand header, the search bar and both sections',
      (tester) async {
    await pumpHome(tester);

    expect(find.text('Hello, Malak'), findsOneWidget);
    // The header uses the same wordmark widget as the login screen.
    expect(find.byType(AppLogo), findsOneWidget);
    expect(find.byIcon(Icons.receipt_long_outlined), findsOneWidget);
    expect(find.byKey(const Key('home_app_bar_favorites')), findsOneWidget);
    expect(find.byKey(const Key('home_app_bar_address')), findsOneWidget);
    expect(
      find.text('Search for your favorite dish or restaurant...'),
      findsOneWidget,
    );
    expect(find.text('Categories'), findsOneWidget);
    expect(find.text('Restaurants'), findsOneWidget);
    // Empty API data never becomes sample categories or restaurants.
    expect(find.text('No categories are available right now'), findsOneWidget);
    expect(find.text('A restaurants category is not available right now'), findsOneWidget);
  });

  testWidgets('keeps the sections below the full-width header',
      (tester) async {
    const size = Size(390, 844);
    await pumpHome(tester, size: size);

    final header = tester.getRect(find.byKey(const Key('home_header')));
    // Full-bleed band anchored at the very top edge, no outer margins.
    expect(header.top, 0);
    expect(header.left, 0);
    expect(header.right, size.width);

    // The search field lives inside the header, not in the scrolling content.
    expect(
      find.descendant(
        of: find.byKey(const Key('home_header')),
        matching: find.byKey(const Key('home_search_bar')),
      ),
      findsOneWidget,
    );

    // Categories, the promo banner and the restaurants stay below the band.
    for (final label in <String>['Categories', 'Restaurants']) {
      expect(
        tester.getRect(find.text(label)).top,
        greaterThanOrEqualTo(header.bottom),
        reason: '$label must not sit inside the header',
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('home_header')),
          matching: find.text(label),
        ),
        findsNothing,
      );
    }
  });

  testWidgets('HomePage restaurant retry reaches HomeCubit and recovers',
      (tester) async {
    final categories = FakeMainCategoryRepository(
      categories: <HomeCategory>[homeCategory()],
    );
    final stores = HomeStoreDependencies();
    stores.repository.error = StateError('offline');

    await pumpHome(
      tester,
      categoryRepository: categories,
      storeDependencies: stores,
    );
    _expectNoExceptionWithRenderDump(
      tester,
      'initial HomePage render',
    );
    expect(find.byKey(const Key('home_restaurants_error')), findsOneWidget);
    expect(categories.calls, 1);
    expect(stores.repository.calls, 1);

    stores.repository.error = null;
    stores.repository.stores = const <Store>[testStore];

    final retryButton = find.byKey(const Key('home_restaurants_retry'));
    final homeScrollable = find.descendant(
      of: find.byType(SingleChildScrollView),
      matching: find.byType(Scrollable),
    ).first;
    await tester.scrollUntilVisible(
      retryButton,
      300,
      scrollable: homeScrollable,
    );
    final retryRect = tester.getRect(retryButton);
    final viewportRect = tester.getRect(homeScrollable);
    expect(retryRect.top, greaterThanOrEqualTo(viewportRect.top));
    expect(retryRect.bottom, lessThanOrEqualTo(viewportRect.bottom));
    _expectNoExceptionWithRenderDump(
      tester,
      'scrolling to the retry action',
    );
    await tester.tap(retryButton);
    await tester.pump();
    _expectNoExceptionWithRenderDump(
      tester,
      'retry loading state after tap and pump',
    );
    await tester.pumpAndSettle();

    expect(categories.calls, 1);
    expect(stores.repository.calls, 2);
    expect(find.byKey(const Key('home_restaurants_error')), findsNothing);
    expect(find.text('Nile Kitchen'), findsOneWidget);
    _expectNoExceptionWithRenderDump(
      tester,
      'successful restaurant recovery',
    );
  });

  testWidgets('falls back to a name-less greeting without a stored name',
      (tester) async {
    await pumpHome(tester, userName: null);

    expect(find.text('Welcome'), findsOneWidget);
  });

  testWidgets('renders the Arabic copy when the locale is Arabic',
      (tester) async {
    await pumpHome(tester, locale: const Locale('ar'));

    final homeContext = tester.element(find.byType(HomePage));
    expect(Localizations.localeOf(homeContext).languageCode, 'ar');
    expect(Directionality.of(homeContext), TextDirection.rtl);
    expect(find.text('مرحباً، Malak'), findsOneWidget);
    expect(find.byType(AppLogo), findsOneWidget);
    expect(find.text('التصنيفات'), findsOneWidget);
    expect(find.text('مطاعم'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows the catalog while the header waits for the profile',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final storage = _BlockingSecureStorageService();
    final authSessionCubit = AuthSessionCubit(secureStorageService: storage);
    addTearDown(authSessionCubit.close);
    final categories = FakeMainCategoryRepository();
    final stores = HomeStoreDependencies();

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: <BlocProvider<dynamic>>[
          BlocProvider<AuthSessionCubit>.value(value: authSessionCubit),
          BlocProvider<HomeCubit>(
            create: (_) => HomeCubit(
              secureStorageService: storage,
              getAllMainCategoriesUseCase:
                  GetAllMainCategoriesUseCase(categories),
              getStoresUseCase: stores.useCase,
              catalogPaging: stores.paging,
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: const HomePage(),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.text('Categories'), findsOneWidget);

    storage.release();
    await tester.pumpAndSettle();

    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('Hello, Malak'), findsOneWidget);
  });

  testWidgets('explains a failed load and retries on demand', (tester) async {
    final storage = await pumpHome(tester, failRead: true);

    expect(find.text('Retry loading your name'), findsOneWidget);
    expect(find.text('Categories'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    storage.failRead = false;
    await tester.tap(find.text('Retry loading your name'));
    await tester.pumpAndSettle();

    expect(find.text('Retry loading your name'), findsNothing);
    expect(find.text('Hello, Malak'), findsOneWidget);
  });

  testWidgets('prompts for a delivery address when none is stored',
      (tester) async {
    await pumpHome(tester);

    expect(find.byKey(const Key('home_app_bar_address_text')), findsOneWidget);
    expect(find.text('Select delivery address'), findsOneWidget);
  });

  testWidgets('shows the favourites badge only when the count is positive',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final categories = FakeMainCategoryRepository();
    final stores = HomeStoreDependencies();
    final storage = _FakeSecureStorageService(userName: 'Malak');

    await tester.pumpWidget(
      BlocProvider<HomeCubit>(
        create: (_) => HomeCubit(
          secureStorageService: storage,
          getAllMainCategoriesUseCase: GetAllMainCategoriesUseCase(categories),
          getStoresUseCase: stores.useCase,
          catalogPaging: stores.paging,
        ),
        child: MaterialApp(
          theme: AppTheme.light,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: const HomePage(
            favoritesCount: 3,
            deliveryAddress: 'Minya, El Minya',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('home_favorites_badge')), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.byKey(const Key('home_app_bar_orders')), findsOneWidget);
    expect(find.text('Minya, El Minya'), findsOneWidget);
    expect(find.text('Select delivery address'), findsNothing);
  });

  testWidgets('opens store search with the submitted query', (tester) async {
    await pumpHome(tester);

    await tester.enterText(find.byType(TextFormField), 'pizza');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    final search = tester.widget<HomeStoreSearchPage>(
      find.byType(HomeStoreSearchPage),
    );
    expect(search.query, 'pizza');
  });

  testWidgets('does not overflow on a small phone or a wide window',
      (tester) async {
    await pumpHome(tester, size: const Size(320, 568));
    expect(tester.takeException(), isNull);

    await pumpHome(tester, size: const Size(1280, 800), theme: AppTheme.dark);
    expect(tester.takeException(), isNull);
  });
}

/// Preserve and report a framework exception at the phase where it first
/// appears, including the render tree that owns the failing constraints.
void _expectNoExceptionWithRenderDump(WidgetTester tester, String phase) {
  final exception = tester.takeException();
  if (exception != null) {
    debugPrint('Flutter exception during $phase:');
    debugPrint(exception.toString());
    debugPrint('Render tree during $phase:');
    debugDumpRenderTree();
  }

  // Assert on the captured object (rather than calling takeException again),
  // so the diagnostic read cannot swallow the failure.
  expect(
    exception,
    isNull,
    reason: 'Unexpected Flutter exception during $phase: $exception',
  );
}

class _FakeSecureStorageService extends SecureStorageService {
  _FakeSecureStorageService({this.userName, this.failRead = false})
      : super(const FlutterSecureStorage());

  String? userName;
  bool failRead;
  bool clearCalled = false;

  @override
  Future<String?> getUserName() async {
    if (failRead) {
      throw StateError('Injected storage failure');
    }
    return userName;
  }

  @override
  Future<void> clearAuthData() async {
    clearCalled = true;
  }
}

/// Holds the profile read open so the loading state can be observed.
class _BlockingSecureStorageService extends SecureStorageService {
  _BlockingSecureStorageService() : super(const FlutterSecureStorage());

  final Completer<void> _gate = Completer<void>();

  void release() => _gate.complete();

  @override
  Future<String?> getUserName() async {
    await _gate.future;
    return 'Malak';
  }
}
