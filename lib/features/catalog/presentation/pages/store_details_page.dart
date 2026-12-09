import 'dart:async';

import '../../../../core/widgets/share_text.dart';
import '../widgets/store_offers.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../cart/presentation/cubit/cart_cubit.dart';
import '../../../address/presentation/cubit/address_setup_cubit.dart';
import '../../../address/presentation/cubit/address_setup_state.dart';
import '../../domain/repositories/store_details_repository.dart';
import '../../../cart/presentation/widgets/cart_bar.dart';
import '../../domain/entities/menu_item.dart';
import '../../domain/entities/store.dart';
import '../cubit/store_menu_cubit.dart';
import '../cubit/store_details_cubit.dart';
import '../cubit/store_menu_state.dart';
import '../utils/menu_sections_controller.dart';
import '../widgets/menu_category_tabs.dart';
import '../widgets/menu_filters.dart';
import '../widgets/menu_item_details_sheet.dart';
import '../widgets/menu_item_results_slivers.dart';
import '../widgets/store_details_header.dart';

/// Store page: hero + info card, pinned category chips, the menu, and the cart
/// bar above the persistent navigation bar.
class StoreDetailsPage extends StatefulWidget {
  const StoreDetailsPage(
      {required this.store, this.onOpenCart, this.initialItem, super.key});
  final Store store;
  final MenuItem? initialItem;

  /// Opens the cart destination. Provided by the router so this page never
  /// reaches into the app shell.
  final VoidCallback? onOpenCart;

  @override
  State<StoreDetailsPage> createState() => _StoreDetailsPageState();
}

class _StoreDetailsPageState extends State<StoreDetailsPage> {
  final ScrollController _scrollController = ScrollController();
  final MenuSectionsController _sections = MenuSectionsController();
  bool _nextPageCheckScheduled = false;
  final GlobalKey _productsAnchor = GlobalKey(
    debugLabel: 'store_products_anchor',
  );
  static const double _nextPageThreshold = 360;
  bool _revealingProducts = false;
  int _revealGeneration = 0;
  int _storeGeneration = 0;
  Timer? _categoryRefreshTimer;
  StreamSubscription<AddressSetupState>? _addressSubscription;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    if (widget.initialItem case final item?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_openItem(item));
      });
    }
    final addressCubit = context.read<AddressSetupCubit?>();
    final details = context.read<StoreDetailsCubit?>();
    if (addressCubit != null && details != null) {
      _addressSubscription = addressCubit.stream.listen((state) {
        // A transient loading/error state with no list does not mean the
        // selected address was actually removed.
        if (state.addresses.isEmpty &&
            (state.status == AddressSetupStatus.loading ||
                state.status == AddressSetupStatus.error ||
                state.status == AddressSetupStatus.initial)) return;
        final address = state.selectedAddress;
        final location = address == null
            ? null
            : StoreDetailsLocation(address.latitude, address.longitude);
        unawaited(details.changeLocation(location));
      });
    }
    unawaited(context.read<StoreMenuCubit>().load());
    _categoryRefreshTimer = Timer.periodic(const Duration(minutes: 3), (_) {
      if (!mounted ||
          (WidgetsBinding.instance.lifecycleState != null &&
              WidgetsBinding.instance.lifecycleState !=
                  AppLifecycleState.resumed) ||
          ModalRoute.of(context)?.isCurrent == false ||
          !TickerMode.of(context)) return;
      unawaited(context.read<StoreMenuCubit>().refreshCategoriesSilently());
      final details = context.read<StoreDetailsCubit?>();
      if (details != null) unawaited(details.load(force: true));
    });
  }

  @override
  void didUpdateWidget(covariant StoreDetailsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store.id.toLowerCase() != widget.store.id.toLowerCase()) {
      _storeGeneration++;
      _revealGeneration++;
      _revealingProducts = false;
      unawaited(context.read<StoreMenuCubit>().changeStore(widget.store.id));
      final details = context.read<StoreDetailsCubit?>();
      if (details != null) unawaited(details.changeStore(widget.store));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scrollController.hasClients) {
          _scrollController.jumpTo(0);
        }
      });
    }
  }

  double get _pinnedBottom =>
      MenuCategoryTabsDelegate.barHeight + MediaQuery.paddingOf(context).top;

  bool get _reduceMotion {
    final media = MediaQuery.of(context);
    return media.disableAnimations || media.accessibleNavigation;
  }

  /// Coalesce scroll ticks and page arrivals so the tab highlight reads the
  /// latest laid-out rows once per frame.
  void _onScroll() => _scheduleNextPageCheck();

  /// Load the selected category across all its pages, including items that
  /// have not arrived through the unfiltered menu yet.
  void _selectCategory(String id) {
    final menu = context.read<StoreMenuCubit>();
    final before = menu.state.filters.menuCategoryId;
    unawaited(menu.selectCategory(id));
    if (menu.state.filters.menuCategoryId != before) _revealProducts();
    unawaited(menu.refreshCategoriesSilently());
  }

  Future<void> _selectAll() async {
    // Discard a category reveal queued before the All tab was tapped.
    _revealGeneration++;
    _revealingProducts = false;
    final menu = context.read<StoreMenuCubit>();
    final filters = menu.state.filters;
    if (filters.menuCategoryId != null || filters.saleOnly) {
      unawaited(menu.selectAllProducts());
    }
    unawaited(menu.refreshCategoriesSilently());
    await _sections.scrollToTop(_scrollController, animate: !_reduceMotion);
  }

  void _scheduleNextPageCheck() {
    if (_nextPageCheckScheduled) return;
    _nextPageCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _nextPageCheckScheduled = false;
      if (!mounted) return;
      _sections.update(_scrollController, pinnedBottom: _pinnedBottom);
      _maybeLoadNextPage();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _maybeLoadNextPage() {
    // No scroll-direction check: a fling that ends exactly at the threshold
    // reports "idle" and used to be missed, which left the list stuck. The
    // cubit ignores a request while one is loading, so repeats are harmless.
    if (_revealingProducts ||
        !_scrollController.hasClients ||
        !_scrollController.position.hasContentDimensions ||
        _scrollController.position.extentAfter > _nextPageThreshold) return;
    unawaited(context.read<StoreMenuCubit>().loadNextPage());
  }

  void _revealProducts() {
    final generation = ++_revealGeneration;
    _revealingProducts = true;
    // A new filter can arrive while the All tab's scroll is still animating.
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(_scrollController.offset);
    }
    FocusScope.of(context).unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || generation != _revealGeneration) return;
      final target = _productsAnchor.currentContext;
      if (target == null || !_scrollController.hasClients) {
        _revealingProducts = false;
        return;
      }
      final media = MediaQuery.of(context);
      final reduceMotion =
          media.disableAnimations || media.accessibleNavigation;
      unawaited(
        Scrollable.ensureVisible(
          target,
          duration:
              reduceMotion ? Duration.zero : const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        ).whenComplete(() {
          if (mounted && generation == _revealGeneration) {
            _revealingProducts = false;
            _scheduleNextPageCheck();
          }
        }),
      );
    });
  }

  /// Opens the product sheet and, when the person confirms, adds the chosen
  /// configuration to the cart.
  Future<void> _openItem(MenuItem item) async {
    FocusScope.of(context).unfocus();
    final generation = _storeGeneration;
    final media = MediaQuery.of(context);
    final selection = await showModalBottomSheet<MenuItemSelection>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 760),
      sheetAnimationStyle: media.disableAnimations || media.accessibleNavigation
          ? AnimationStyle.noAnimation
          : null,
      builder: (_) {
        final details = context.read<StoreDetailsCubit?>();
        final store = details?.state.store ?? widget.store;
        final copy = AppLocalizations.of(context).orders;
        final sheet = MenuItemDetailsSheet(
          item: item,
          canOrder: store.canAcceptOrders,
          orderUnavailableMessage: !store.hasAvailableFulfillment
              ? copy.noFulfillment
              : store.isActive && store.isOpenNow == null
                  ? copy.storeAvailabilityUnknown
                  : null,
          onShare: () {
            final arabic =
                AppLocalizations.of(context).locale.languageCode == 'ar';
            unawaited(shareText(
                context,
                [
                  arabic ? item.nameAr : item.nameEn,
                  arabic ? store.nameAr : store.nameEn,
                  if (item.imageUrl.isNotEmpty) item.imageUrl,
                ].join('\n')));
          },
        );
        return details == null
            ? sheet
            : BlocProvider<StoreDetailsCubit>.value(
                value: details, child: sheet);
      },
    );
    if (!mounted || generation != _storeGeneration || selection == null) return;
    await _addToCart(
      item,
      selection.optionId,
      selection.addonIds,
      quantity: selection.quantity,
    );
  }

  /// Quick add from the row: plain products go straight into the cart,
  /// products with choices open the sheet first.
  Future<void> _quickAdd(MenuItem item) async {
    if (item.options.isNotEmpty || item.addons.isNotEmpty) {
      await _openItem(item);
      return;
    }
    await _addToCart(item, null, const <String>{});
  }

  Future<void> _addToCart(
    MenuItem item,
    String? optionId,
    Set<String> addonIds, {
    int quantity = 1,
  }) async {
    final cart = context.read<CartCubit>();
    final result = await cart.add(
      menuItemId: item.id,
      storeId: widget.store.id,
      menuItemOptionId: optionId,
      addonIds: addonIds.toList(growable: false),
      quantity: quantity,
    );
    // `busy` = this tap was merged into an add already on its way.
    if (!mounted || result == CartMutationResult.busy) return;
    // Success is silent: the stepper on the row and the cart bar already show
    // it. Only a problem gets a message.
    if (result == CartMutationResult.success) return;
    final l10n = AppLocalizations.of(context);
    final copy = l10n.cart;
    final availability = cart.state.failure?.backendCode;
    final message = switch (availability) {
      'store_closed' => l10n.orders.storeClosed,
      'store_availability_unknown' => l10n.orders.storeAvailabilityUnknown,
      'no_fulfillment' => l10n.orders.noFulfillment,
      _ when result == CartMutationResult.storeConflict => copy.storeConflict,
      _ when cart.state.items.isNotEmpty => copy.addFailedWithCart,
      _ => copy.actionFailed,
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _openFilters() {
    final cubit = context.read<StoreMenuCubit>();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) {
        final details = context.read<StoreDetailsCubit?>();
        final sheet = BlocProvider<StoreMenuCubit>.value(
            value: cubit, child: const MenuFiltersSheet());
        return details == null
            ? sheet
            : BlocProvider<StoreDetailsCubit>.value(
                value: details, child: sheet);
      },
    );
  }

  @override
  void dispose() {
    _revealGeneration++;
    _categoryRefreshTimer?.cancel();
    _addressSubscription?.cancel();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _sections.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    return Scaffold(
      backgroundColor: colors.background,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: (Theme.of(context).brightness == Brightness.dark
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark)
            .copyWith(statusBarColor: Colors.transparent),
        child: SafeArea(top: false, bottom: false, child: _buildBody()),
      ),
    );
  }

  Future<void> _refresh() async {
    final details = context.read<StoreDetailsCubit?>();
    final tasks = <Future<void>>[context.read<StoreMenuCubit>().load()];
    if (details != null) {
      tasks.add(details.load(force: true));
    }
    await Future.wait<void>(tasks);
  }

  Widget _buildBody() {
    return Builder(builder: (context) {
      return Stack(children: [
        Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: BlocListener<StoreMenuCubit, StoreMenuState>(
              // A page that does not fill the screen would never scroll, so
              // after every new page check again whether more is needed.
              listenWhen: (before, after) =>
                  !identical(before.products.items, after.products.items) ||
                  before.products.pageNumber != after.products.pageNumber,
              listener: (_, __) => _scheduleNextPageCheck(),
              child: RefreshIndicator(
                onRefresh: _refresh,
                child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                key: const PageStorageKey('store_details_scroll'),
                controller: _scrollController,
                cacheExtent: 1200,
                slivers: [
                  SliverToBoxAdapter(
                    child: _DetailsHeader(fallback: widget.store),
                  ),
                  // Marker just above the pinned chips, so revealing it puts the
                  // first product right under them.
                  SliverToBoxAdapter(
                    child: SizedBox(
                      key: _productsAnchor,
                      child: const SizedBox(key: Key('menu_products_anchor')),
                    ),
                  ),
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: MenuCategoryTabsDelegate(
                      topInset: MediaQuery.paddingOf(context).top,
                      sections: _sections,
                      onOpenFilters: _openFilters,
                      onSelectCategory: _selectCategory,
                      onSelectAll: _selectAll,
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: StoreOffers(
                        onOpenItem: _openItem,
                        onViewAll: () {
                          final menu = context.read<StoreMenuCubit>();
                          unawaited(menu.showOffers());
                          _revealProducts();
                        }),
                  ),
                  const SliverToBoxAdapter(child: _MenuCacheNotice()),
                  MenuItemResultsSliver(
                    sections: _sections,
                    onItemTap: _openItem,
                    onAddTap: _quickAdd,
                    canOrderWithoutDetails: widget.store.canAcceptOrders,
                  ),
                  const MenuItemPaginationSliver(),
                  const SliverToBoxAdapter(child: SizedBox(height: 104)),
                ],
                ),
              ),
            ),
          ),
        ),
        PositionedDirectional(
          bottom: 0,
          start: 0,
          end: 0,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: CartBar(
                  onTap: widget.onOpenCart == null
                      ? null
                      : () {
                          context
                              .read<CartCubit>()
                              .rememberStore(widget.store.id);
                          widget.onOpenCart!();
                        }),
            ),
          ),
        ),
      ]);
    });
  }
}

class _DetailsHeader extends StatelessWidget {
  const _DetailsHeader({required this.fallback});
  final Store fallback;
  @override
  Widget build(BuildContext context) {
    final cubit = context.read<StoreDetailsCubit?>();
    if (cubit == null) return StoreDetailsHeader(store: fallback);
    return BlocBuilder<StoreDetailsCubit, StoreDetailsState>(
      bloc: cubit,
      builder: (context, state) {
        final ar = AppLocalizations.of(context).locale.languageCode == 'ar';
        final colors = Theme.of(context).extension<AppSemanticColors>() ??
            AppSemanticColors.light;
        return Column(children: [
          StoreDetailsHeader(store: state.store),
          if (state.stale)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(children: [
                Expanded(
                    child: Text(
                        state.failed
                            ? (ar
                                ? 'تعذر تحديث بيانات المطعم؛ المعروض قديم.'
                                : 'Could not refresh store details; shown data may be outdated.')
                            : (ar
                                ? 'جارٍ تحديث بيانات المطعم'
                                : 'Refreshing store details'),
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: colors.mutedText))),
                if (state.failed)
                  TextButton(
                      onPressed: () => cubit.load(force: true),
                      child: Text(AppLocalizations.of(context).catalog.retry)),
              ]),
            ),
        ]);
      },
    );
  }
}

class _MenuCacheNotice extends StatelessWidget {
  const _MenuCacheNotice();
  @override
  Widget build(BuildContext context) => BlocBuilder<StoreMenuCubit,
          StoreMenuState>(
      buildWhen: (a, b) =>
          a.categories.stale != b.categories.stale ||
          a.categories.failure != b.categories.failure ||
          a.products.stale != b.products.stale ||
          a.products.failure != b.products.failure,
      builder: (context, state) {
        if (!state.categories.stale && !state.products.stale)
          return const SizedBox.shrink();
        final ar = AppLocalizations.of(context).locale.languageCode == 'ar';
        final failed =
            state.categories.failure != null || state.products.failure != null;
        final colors = Theme.of(context).extension<AppSemanticColors>() ??
            AppSemanticColors.light;
        return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(children: [
              Expanded(
                  child: Text(
                      failed
                          ? (ar
                              ? 'تعذر تحديث القائمة؛ قد تكون البيانات المعروضة قديمة.'
                              : 'Could not refresh the menu; shown data may be outdated.')
                          : (ar
                              ? 'جارٍ تحديث بيانات القائمة'
                              : 'Refreshing menu data'),
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: colors.mutedText))),
              if (failed)
                TextButton(
                    onPressed: () {
                      final cubit = context.read<StoreMenuCubit>();
                      if (state.categories.failure != null)
                        cubit.retryCategories();
                      if (state.products.failure != null) cubit.retryProducts();
                    },
                    child: Text(AppLocalizations.of(context).catalog.retry)),
            ]));
      });
}
