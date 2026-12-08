import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/core/theme/app_theme.dart';
import 'package:luqma_app/features/favorites/domain/queries/favorite_paging.dart';
import 'package:luqma_app/features/favorites/domain/usecases/add_to_favorites_use_case.dart';
import 'package:luqma_app/features/favorites/domain/usecases/get_my_favorites_use_case.dart';
import 'package:luqma_app/features/favorites/domain/usecases/remove_from_favorites_use_case.dart';
import 'package:luqma_app/features/favorites/presentation/cubit/favorites_cubit.dart';
import 'package:luqma_app/features/favorites/presentation/cubit/favorites_state.dart';
import 'package:luqma_app/features/favorites/presentation/pages/favorites_page.dart';

import '../support/favorite_fixtures.dart';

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

void main() {
  final items = [
    favoriteItem(
        imageUrl: null,
        nameEn: 'Grilled chicken platter with an extra long name',
        nameAr: 'طبق دجاج مشوي مع اسم طويل جدا للاختبار',
        price: 1250.75,
        compareAtPrice: 1500),
    favoriteItem(
        id: 'b',
        menuItemId: otherFavoriteMenuItemId,
        imageUrl: null,
        isAvailable: false),
  ];
  final states = <String, FavoritesState>{
    'populated': FavoritesState(
        status: FavoritesStatus.populated, items: items, totalCount: 2),
    'empty': const FavoritesState(status: FavoritesStatus.empty),
    'error': const FavoritesState(status: FavoritesStatus.error),
  };
  for (final entry in states.entries) {
    for (final locale in const [Locale('ar'), Locale('en')]) {
      for (final scale in scales) {
        for (final size in sizes) {
          testWidgets(
              'favorites ${entry.key} ${locale.languageCode} ${size.width.toInt()}x${size.height.toInt()} x$scale',
              (tester) async {
            await tester.binding.setSurfaceSize(size);
            addTearDown(() => tester.binding.setSurfaceSize(null));
            final repository = FakeFavoritesRepository();
            final cubit = FavoritesCubit(
              addToFavoritesUseCase: AddToFavoritesUseCase(repository),
              removeFromFavoritesUseCase:
                  RemoveFromFavoritesUseCase(repository),
              getMyFavoritesUseCase: GetMyFavoritesUseCase(repository),
              paging: const FavoritePaging(),
              repository: repository,
              getAuthenticatedUserId: () async => 'u',
            );
            addTearDown(cubit.close);
            Future<void> noop() async {}
            await tester.pumpWidget(BlocProvider<FavoritesCubit>.value(
              value: cubit,
              child: MaterialApp(
                locale: locale,
                theme: AppTheme.light,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: Scaffold(
                  body: FavoritesPageContent(
                    state: entry.value,
                    onRetry: noop,
                    onLoadMore: noop,
                    onRetryMore: noop,
                  ),
                ),
              ),
            ));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 500));
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  }
}
