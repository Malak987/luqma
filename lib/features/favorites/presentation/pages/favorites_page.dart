import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/routing/catalog_route_arguments.dart';
import '../../../catalog/domain/entities/menu_item.dart';
import '../../../catalog/domain/usecases/find_menu_item_use_case.dart';
import '../../../catalog/presentation/widgets/menu_item_details_sheet.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../catalog/presentation/widgets/menu_item_card.dart'
    show MenuArtworkPlaceholder;
import '../../../../core/widgets/app_network_image.dart';
import '../../../catalog/domain/entities/store.dart';
import '../../../catalog/domain/queries/menu_item_query.dart';
import '../../../catalog/domain/repositories/store_menu_repository.dart';
import '../../../catalog/domain/usecases/get_store_details_use_case.dart';
import '../widgets/favorite_toggle_button.dart';
import '../../domain/usecases/resolve_favorite_stores.dart';
import '../../domain/entities/favorite_menu_item.dart';
import '../cubit/favorites_cubit.dart';
import '../cubit/favorites_state.dart';

/// The persistent-shell Favorites destination. Its count and contents both
/// come from the same authenticated FavoritesCubit that drives menu hearts.
class FavoritesPage extends StatelessWidget {
  const FavoritesPage({this.onBrowseRestaurants, this.onBack, super.key});

  final VoidCallback? onBrowseRestaurants;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    return Scaffold(
      key: const Key('favorites_page'),
      backgroundColor: colors.background,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: Theme.of(context).brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        child: SafeArea(
          bottom: false,
          child: BlocBuilder<FavoritesCubit, FavoritesState>(
            buildWhen: (previous, current) =>
                previous.status != current.status ||
                !listEquals(previous.items, current.items) ||
                previous.totalCount != current.totalCount ||
                !setEquals(previous.favoriteIds, current.favoriteIds) ||
                previous.loadingMore != current.loadingMore ||
                previous.nextPageFailure != current.nextPageFailure ||
                previous.hasNextPage != current.hasNextPage ||
                previous.failure != current.failure,
            builder: (context, state) => FavoritesPageContent(
              state: state,
              onRetry: context.read<FavoritesCubit>().refresh,
              onLoadMore: context.read<FavoritesCubit>().loadNextPage,
              onRetryMore: context.read<FavoritesCubit>().retryNextPage,
              onBrowseRestaurants: onBrowseRestaurants,
              onBack: onBack,
            ),
          ),
        ),
      ),
    );
  }
}

/// State-only body so empty/loading/error/pagination layouts stay independently
/// testable and keep API/business behavior out of widgets.
class FavoritesPageContent extends StatelessWidget {
  const FavoritesPageContent({
    required this.state,
    required this.onRetry,
    required this.onLoadMore,
    required this.onRetryMore,
    this.onBrowseRestaurants,
    this.onBack,
    super.key,
  });

  final FavoritesState state;
  final Future<void> Function() onRetry;
  final Future<void> Function() onLoadMore;
  final Future<void> Function() onRetryMore;
  final VoidCallback? onBrowseRestaurants;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).favorites;
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    final theme = Theme.of(context);

    if ((state.status == FavoritesStatus.initial || state.isLoading) &&
        state.items.isEmpty) {
      return _CenteredFeedback(
        key: const Key('favorites_loading_state'),
        icon: Icons.favorite_border_rounded,
        title: copy.loading,
        message: copy.loading,
        loading: true,
      );
    }
    if (state.hasError && state.items.isEmpty) {
      return _CenteredFeedback(
        key: const Key('favorites_error_state'),
        icon: Icons.cloud_off_outlined,
        title: copy.loadFailed,
        message: copy.actionFailed,
        action: AppButton(
          key: const Key('favorites_retry_button'),
          width: 220,
          text: copy.retry,
          onPressed: () => onRetry(),
        ),
      );
    }
    if (state.isEmpty) {
      return _CenteredFeedback(
        key: const Key('favorites_empty_state'),
        icon: Icons.favorite_border_rounded,
        title: copy.emptyTitle,
        message: copy.emptyMessage,
        action: onBrowseRestaurants == null
            ? null
            : AppButton(
                key: const Key('favorites_browse_restaurants'),
                width: 220,
                text: copy.browseRestaurants,
                onPressed: onBrowseRestaurants,
              ),
      );
    }

    return RefreshIndicator(
      color: colors.primary,
      onRefresh: onRetry,
      child: CustomScrollView(
        key: const Key('favorites_populated_state'),
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: <Widget>[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            sliver: SliverToBoxAdapter(
              child: Stack(alignment: Alignment.center, children: [
                const SizedBox(height: 48, width: double.infinity),
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 48),
                    child: Semantics(
                        header: true,
                        child: Text(copy.title,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineSmall?.copyWith(
                                color: colors.link,
                                fontWeight: FontWeight.w800)))),
                if (onBack != null || Navigator.canPop(context))
                  PositionedDirectional(
                    start: 0,
                    child: Material(
                      color: colors.surface,
                      shape:
                          CircleBorder(side: BorderSide(color: colors.border)),
                      child: BackButton(color: colors.link, onPressed: onBack),
                    ),
                  ),
              ]),
            ),
          ),
          if (state.hasError && state.items.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              sliver: SliverToBoxAdapter(
                child: _FavoritesRefreshFailureBanner(onRetry: onRetry),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            sliver: _FavoriteGroups(items: state.items),
          ),
          SliverToBoxAdapter(
            child: _FavoritesPaginationFooter(
              state: state,
              onLoadMore: onLoadMore,
              onRetry: onRetryMore,
            ),
          ),
          SliverToBoxAdapter(
              child: _FavoriteSuggestions(
            favorites: state.items,
            favoriteIds: state.favoriteIds,
            onBrowse: onBrowseRestaurants,
          )),
          const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.xl)),
        ],
      ),
    );
  }
}

class _FavoritesRefreshFailureBanner extends StatelessWidget {
  const _FavoritesRefreshFailureBanner({required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).favorites;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Semantics(
      liveRegion: true,
      child: Container(
        key: const Key('favorites_refresh_error'),
        decoration: BoxDecoration(
          color: colors.errorContainer,
          borderRadius: AppRadius.smallRadius,
        ),
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              copy.actionFailed,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onErrorContainer,
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                key: const Key('favorites_refresh_retry'),
                onPressed: () => onRetry(),
                icon: const Icon(Icons.refresh_rounded),
                label: Text(copy.retry),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FavoriteGroups extends StatefulWidget {
  const _FavoriteGroups({required this.items});
  final List<FavoriteMenuItem> items;

  @override
  State<_FavoriteGroups> createState() => _FavoriteGroupsState();
}

class _FavoriteGroupsState extends State<_FavoriteGroups> {
  final _stores = <String, String>{};
  final _checked = <String>{};
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant _FavoriteGroups oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.items, widget.items)) _resolve();
  }

  Future<void> _resolve() async {
    if (!sl.isRegistered<StoreMenuRepository>()) return;
    final missing = {
      for (final item in widget.items)
        if (item.storeId == null &&
            !_checked.contains(item.menuItemId.toLowerCase()))
          item.menuItemId.toLowerCase(),
    };
    final generation = ++_generation;
    if (missing.isEmpty) return;
    bool isCurrent() => mounted && generation == _generation;
    try {
      final stores = await ResolveFavoriteStores(sl<StoreMenuRepository>())(
          missing, isCurrent);
      if (!isCurrent()) return;
      setState(() {
        _checked.addAll(missing);
        _stores.addAll(stores);
      });
    } catch (_) {
      // Catalog enrichment is optional for rendering saved dishes.
    }
  }

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<FavoriteMenuItem>>{};
    final storeIds = <String, String>{};
    for (final item in widget.items) {
      final itemId = item.menuItemId.toLowerCase();
      final storeId = item.storeId ?? _stores[itemId];
      final key = storeId?.toLowerCase() ?? 'item:$itemId';
      if (storeId != null) storeIds[key] = storeId;
      groups.putIfAbsent(key, () => []).add(item);
    }
    final keys = groups.keys.toList(growable: false);
    return SliverList.separated(
      itemCount: keys.length,
      itemBuilder: (context, index) {
        final key = keys[index];
        return _FavoriteGroup(
            key: ValueKey(key), storeId: storeIds[key], items: groups[key]!);
      },
      findItemIndexCallback: (key) {
        final index = keys.indexWhere((id) => key == ValueKey(id));
        return index < 0 ? null : index;
      },
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
    );
  }
}

class _FavoriteGroup extends StatefulWidget {
  const _FavoriteGroup({required this.items, this.storeId, super.key});
  final String? storeId;
  final List<FavoriteMenuItem> items;
  @override
  State<_FavoriteGroup> createState() => _FavoriteGroupState();
}

class _FavoriteGroupState extends State<_FavoriteGroup> {
  late final Future<Store?> _store = _loadStore();

  Future<Store?> _loadStore() async {
    final id = widget.storeId;
    if (id == null || !sl.isRegistered<GetStoreDetailsUseCase>()) return null;
    return (await sl<GetStoreDetailsUseCase>()(id)).store;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    final l = AppLocalizations.of(context);
    final first = widget.items.first;
    return Material(
      color: colors.surface,
      elevation: 1,
      shadowColor: colors.accent.withValues(alpha: .25),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: colors.border)),
      child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.storeId != null ||
                  first.storeNameAr != null ||
                  first.storeNameEn != null)
                FutureBuilder<Store?>(
                    future: _store,
                    builder: (context, snapshot) {
                      final store = snapshot.data;
                      final name = l.orders.ar
                          ? (store?.nameAr ??
                              first.storeNameAr ??
                              first.storeNameEn)
                          : (store?.nameEn ??
                              first.storeNameEn ??
                              first.storeNameAr);
                      if (name == null) return const SizedBox.shrink();
                      final rating = store?.averageRating;
                      final count = store?.ratingsCount;
                      return Column(children: [
                        Row(children: [
                          CircleAvatar(
                              radius: 17,
                              backgroundColor: colors.iconSurface,
                              child: Icon(Icons.storefront_outlined,
                                  color: colors.link, size: 17)),
                          const SizedBox(width: 10),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text(name,
                                    style:
                                        Theme.of(context).textTheme.titleSmall),
                                if (rating != null &&
                                    count != null &&
                                    count > 0)
                                  Text(
                                      '★ ${l.catalog.ratingWithCount(rating, count)}',
                                      style: TextStyle(color: colors.link)),
                              ])),
                        ]),
                        Divider(height: 20, color: colors.divider),
                      ]);
                    }),
              for (final (index, item) in widget.items.indexed) ...[
                if (index != 0) Divider(height: 24, color: colors.divider),
                FavoriteMenuItemCard(
                    key: Key('favorite_item_${item.menuItemId.toLowerCase()}'),
                    item: item,
                    storeId: widget.storeId),
              ],
            ],
          )),
    );
  }
}

class FavoriteMenuItemCard extends StatelessWidget {
  const FavoriteMenuItemCard({required this.item, this.storeId, super.key});
  final FavoriteMenuItem item;
  final String? storeId;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    final name = item.nameFor(l.orders.ar);
    final description = item.descriptionFor(l.orders.ar);
    void open() => _openFavoriteItem(context, item.menuItemId,
        storeId: storeId ?? item.storeId);
    return InkWell(
      onTap: open,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Stack(children: [
            _DishPhoto(imageUrl: item.imageUrl, width: 80, height: 88),
            if (item.hasSale)
              PositionedDirectional(
                  bottom: 4,
                  start: 4,
                  end: 4,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                        color: colors.primary,
                        borderRadius: BorderRadius.circular(8)),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 2),
                        child: Text(l.catalog.sale,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall
                                ?.copyWith(color: colors.onPrimary))),
                  )),
          ]),
          const SizedBox(width: 12),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Row(children: [
                  Expanded(
                      child: Text(name,
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800))),
                  FavoriteToggleButton(
                      menuItemId: item.menuItemId,
                      foregroundColor: colors.link,
                      backgroundColor: Colors.transparent),
                ]),
                if (description.isNotEmpty)
                  Text(description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: colors.mutedText)),
                if (!item.isAvailable)
                  _AvailabilityPill(text: l.favorites.unavailable),
                const SizedBox(height: 6),
                Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(l.cart.amount(item.price),
                          style: theme.textTheme.titleLarge?.copyWith(
                              color: colors.link, fontWeight: FontWeight.w800)),
                      if (item.hasSale)
                        Text(l.cart.amount(item.compareAtPrice!),
                            style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.mutedText,
                                decoration: TextDecoration.lineThrough,
                                decorationColor: const Color(0xff7b1e28),
                                decorationThickness: 2)),
                    ]),
                const SizedBox(height: 4),
                FilledButton(
                    onPressed: item.isAvailable ? open : null,
                    style: FilledButton.styleFrom(
                        backgroundColor: colors.primary,
                        foregroundColor: colors.onPrimary),
                    child: Text(l.orders.ar ? 'شراء' : 'Buy')),
              ])),
        ]),
      ),
    );
  }
}

class _DishPhoto extends StatelessWidget {
  const _DishPhoto(
      {required this.imageUrl, required this.width, required this.height});
  final String? imageUrl;
  final double width, height;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
            width: width,
            height: height,
            child: AppNetworkImage(
              url: imageUrl,
              placeholder: const MenuArtworkPlaceholder(),
            )),
      );
}

class _FavoriteSuggestions extends StatefulWidget {
  const _FavoriteSuggestions(
      {required this.favorites, required this.favoriteIds, this.onBrowse});
  final Set<String> favoriteIds;
  final List<FavoriteMenuItem> favorites;
  final VoidCallback? onBrowse;

  @override
  State<_FavoriteSuggestions> createState() => _FavoriteSuggestionsState();
}

class _FavoriteSuggestionsState extends State<_FavoriteSuggestions> {
  late final Future<List<MenuItem>> _suggestions = _load();

  Future<List<MenuItem>> _load() async {
    if (!sl.isRegistered<StoreMenuRepository>()) return [];
    final page = await sl<StoreMenuRepository>().getItems(const MenuItemQuery(
      storeId: '',
      pageNumber: 1,
      pageSize: 20,
    ));
    return page.items;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    return FutureBuilder<List<MenuItem>>(
        future: _suggestions,
        builder: (context, snapshot) {
          final ids = {
            ...widget.favoriteIds,
            for (final item in widget.favorites)
              item.menuItemId.trim().toLowerCase(),
          };
          String normalize(String name) =>
              name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
          final arabicNames = {
            for (final item in widget.favorites) normalize(item.nameAr)
          };
          final englishNames = {
            for (final item in widget.favorites) normalize(item.nameEn)
          };
          final items = <MenuItem>[];
          for (final item in snapshot.data ?? const <MenuItem>[]) {
            final id = item.id.trim().toLowerCase();
            final ar = normalize(item.nameAr);
            final en = normalize(item.nameEn);
            if (!item.isActive ||
                ids.contains(id) ||
                (ar.isNotEmpty && arabicNames.contains(ar)) ||
                (en.isNotEmpty && englishNames.contains(en))) continue;
            ids.add(id);
            arabicNames.add(ar);
            englishNames.add(en);
            items.add(item);
            if (items.length == 6) break;
          }
          if (items.isEmpty) return const SizedBox.shrink();
          return Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(children: [
                        Expanded(
                            child: Text(
                                l.orders.ar
                                    ? 'توصيات قد تعجبك'
                                    : 'You may also like',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(color: colors.link))),
                        if (widget.onBrowse != null)
                          TextButton(
                              onPressed: widget.onBrowse,
                              child:
                                  Text(l.orders.ar ? 'عرض الكل' : 'View all')),
                      ])),
                  SingleChildScrollView(
                    key: const PageStorageKey('favorites_suggestions'),
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final item in items)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: SizedBox(
                              width: 148,
                              child: Card(
                                color: colors.surface,
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  onTap: () => _openFavoriteItem(
                                      context, item.id,
                                      product: item),
                                  child: Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        _DishPhoto(
                                            imageUrl: item.imageUrl,
                                            width: double.infinity,
                                            height: 84),
                                        const SizedBox(height: 6),
                                        Text(
                                            l.orders.ar
                                                ? item.nameAr
                                                : item.nameEn,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis),
                                        const SizedBox(height: 4),
                                        Text(l.cart.amount(item.price),
                                            style: TextStyle(
                                                color: colors.link,
                                                fontWeight: FontWeight.w700)),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ));
        });
  }
}

Future<void> _openFavoriteItem(BuildContext context, String itemId,
    {String? storeId, MenuItem? product}) async {
  if (storeId != null) {
    try {
      final (store, item) = await (
        sl<GetStoreDetailsUseCase>()(storeId),
        product == null
            ? sl<FindMenuItemUseCase>()(itemId, storeId: storeId)
            : Future<MenuItem?>.value(product),
      ).wait;
      if (!context.mounted) return;
      if (item != null) {
        await Navigator.of(context).pushNamed<void>(AppRoutes.storeDetails,
            arguments:
                StoreDetailsArguments(store: store.store, initialItem: item));
        return;
      }
    } catch (_) {
      if (!context.mounted) return;
    }
  }
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    constraints: const BoxConstraints(maxWidth: 760),
    builder: (_) => product == null
        ? _FavoriteProductLoader(id: itemId, storeId: storeId)
        : MenuItemDetailsSheet(
            item: product,
            canOrder: false,
            orderUnavailableMessage:
                AppLocalizations.of(context).orders.storeAvailabilityUnknown,
          ),
  );
}

class _FavoriteProductLoader extends StatefulWidget {
  const _FavoriteProductLoader({required this.id, this.storeId});
  final String id;
  final String? storeId;
  @override
  State<_FavoriteProductLoader> createState() => _FavoriteProductLoaderState();
}

class _FavoriteProductLoaderState extends State<_FavoriteProductLoader> {
  late Future<MenuItem?> _future;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() =>
      _future = sl<FindMenuItemUseCase>()(widget.id, storeId: widget.storeId);

  @override
  Widget build(BuildContext context) => FutureBuilder<MenuItem?>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const SizedBox(
                height: 180, child: Center(child: CircularProgressIndicator()));
          }
          final item = snapshot.data;
          if (snapshot.hasError || item == null) {
            final copy = AppLocalizations.of(context).favorites;
            return Material(
              borderRadius: AppRadius.xlargeRadius,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(
                      snapshot.hasError ? copy.actionFailed : copy.unavailable),
                  if (snapshot.hasError)
                    TextButton(
                        onPressed: () => setState(_load),
                        child: Text(copy.retry)),
                ]),
              ),
            );
          }
          return MenuItemDetailsSheet(
            item: item,
            canOrder: false,
            orderUnavailableMessage:
                AppLocalizations.of(context).orders.storeAvailabilityUnknown,
          );
        },
      );
}

class _AvailabilityPill extends StatelessWidget {
  const _AvailabilityPill({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: .1),
        borderRadius: AppRadius.smallRadius,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: AppSpacing.xxs,
        ),
        child: Text(
          text,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: colors.headingText,
                fontWeight: FontWeight.w700,
              ),
        ),
      ),
    );
  }
}

class _FavoritesPaginationFooter extends StatelessWidget {
  const _FavoritesPaginationFooter({
    required this.state,
    required this.onLoadMore,
    required this.onRetry,
  });

  final FavoritesState state;
  final Future<void> Function() onLoadMore;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).favorites;
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    final needsFooter =
        state.loadingMore || state.nextPageFailure != null || state.hasNextPage;
    if (!needsFooter) return const SizedBox(height: AppSpacing.lg);
    return Padding(
      key: const Key('favorites_pagination'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (state.loadingMore) ...<Widget>[
            SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colors.primary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(copy.loading),
          ] else if (state.nextPageFailure != null) ...<Widget>[
            Text(copy.paginationFailed, textAlign: TextAlign.center),
            TextButton(
              key: const Key('favorites_pagination_retry'),
              onPressed: () => onRetry(),
              child: Text(copy.retry),
            ),
          ] else
            TextButton(
              key: const Key('favorites_load_more'),
              onPressed: () => onLoadMore(),
              child: Text(copy.loadMore),
            ),
        ],
      ),
    );
  }
}

class _CenteredFeedback extends StatelessWidget {
  const _CenteredFeedback({
    required this.icon,
    required this.title,
    required this.message,
    this.loading = false,
    this.action,
    super.key,
  });

  final IconData icon;
  final String title;
  final String message;
  final bool loading;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (loading)
              CircularProgressIndicator(color: colors.primary)
            else
              Icon(icon, size: 64, color: colors.mutedText),
            const SizedBox(height: AppSpacing.lg),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                color: colors.headingText,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.mutedText,
              ),
            ),
            if (action != null) ...<Widget>[
              const SizedBox(height: AppSpacing.lg),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}
