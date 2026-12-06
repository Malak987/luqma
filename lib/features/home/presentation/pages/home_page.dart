import 'dart:async';

import 'home_store_search_page.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/di/service_locator.dart';
import '../../../catalog/domain/usecases/get_store_details_use_case.dart';
import '../../../catalog/domain/queries/catalog_identifiers.dart';
import '../../../catalog/domain/usecases/get_stores_use_case.dart';
import '../../../address/presentation/cubit/address_setup_cubit.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/routing/catalog_route_arguments.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/entities/home_ad_banner.dart';
import '../../domain/repositories/home_ads_repository.dart';
import '../../../catalog/domain/usecases/find_menu_item_use_case.dart';
import '../cubit/home_cubit.dart';
import '../cubit/home_state.dart';
import '../utils/home_layout.dart';
import '../widgets/home_app_bar.dart';
import '../widgets/home_categories.dart';
import '../widgets/home_promo_banner.dart';
import '../widgets/home_offer_tickets.dart';
import '../../../offers/domain/store_offer.dart';
import '../../../offers/domain/store_offers_repository.dart';
import '../widgets/home_restaurants_section.dart';
import '../../../shell/presentation/cubit/main_shell_cubit.dart';
import '../../../shell/presentation/cubit/main_shell_state.dart';

/// The Home tab: header, search, categories, promotion and restaurants.
///
/// The page owns no data logic and no navigation chrome. [HomeCubit] loads what
/// the screen needs; the bottom bar lives in the app shell, and signing out
/// lives in the Account tab.
class HomePage extends StatefulWidget {
  const HomePage({
    this.onBrowseRestaurants,
    this.onOpenFavorites,
    this.onOpenNotifications,
    this.onOpenAddressPicker,
    this.deliveryAddress,
    this.favoritesCount = 0,
    this.hasUnreadNotifications = false,
    this.ads = const <HomeAdBanner>[],
    this.getOffers,
    super.key,
  });

  /// Called by "See all" and the promo call-to-action. The shell uses it to
  /// switch to the restaurants tab, so Home never reaches into navigation.
  final VoidCallback? onBrowseRestaurants;

  /// Called by the favourites button in the header; the shell switches tabs.
  final VoidCallback? onOpenFavorites;

  /// Called by the notifications button. When absent the header still shows the
  /// action and Home reports that the screen is not available yet.
  final VoidCallback? onOpenNotifications;

  /// Opens the delivery-address sheet. The shell owns that flow because it owns
  /// the address cubit, so Home stays free of shell internals.
  final VoidCallback? onOpenAddressPicker;

  /// Localized one-line summary of the selected address, fed by the shell.
  final String? deliveryAddress;

  /// Live favourites count from the shell's `FavoritesCubit`.
  final int favoritesCount;

  /// Whether the notifications action should show its unread dot.
  final bool hasUnreadNotifications;

  /// Active promotional banners. Empty keeps the built-in default banner.
  final List<HomeAdBanner> ads;
  final GetStoreOffersUseCase? getOffers;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Timer? _categoryRefreshTimer;

  @override
  void initState() {
    super.initState();
    context.read<HomeCubit>().load();
    _categoryRefreshTimer = Timer.periodic(const Duration(minutes: 3), (_) {
      if (!mounted ||
          (WidgetsBinding.instance.lifecycleState != null &&
              WidgetsBinding.instance.lifecycleState !=
                  AppLifecycleState.resumed) ||
          ModalRoute.of(context)?.isCurrent == false) return;
      if (context.findAncestorWidgetOfExactType<
                  BlocProvider<MainShellCubit>>() !=
              null &&
          context.read<MainShellCubit>().state.tab != MainShellTab.home) return;
      unawaited(context.read<HomeCubit>().loadCategories(forceRefresh: true));
    });
  }

  @override
  void dispose() {
    _categoryRefreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;

    return BlocBuilder<HomeCubit, HomeState>(
      builder: (context, state) {
        return Scaffold(
          backgroundColor: colors.background,
          body: Column(
            children: <Widget>[
              _buildHomeAppBar(context, state),
              if (state.isLoading)
                const LinearProgressIndicator()
              else if (state.hasFailure)
                TextButton.icon(
                  onPressed: context.read<HomeCubit>().retryProfile,
                  icon: const Icon(Icons.refresh),
                  label: Text(AppLocalizations.of(context).home.retryProfileName),
                ),
              Expanded(child: _buildContent(context, state)),
            ],
          ),
        );
      },
    );
  }

  /// The header is pure presentation: name, address summary, favourites count
  /// and every tap handler arrive from the shell. No cubit lookup, no fallback
  /// try/catch — a missing callback simply leaves that action inert.
  Widget _buildHomeAppBar(BuildContext context, HomeState state) {
    return HomeAppBar(
      userName: state.userName,
      deliveryAddress: widget.deliveryAddress,
      favoritesCount: widget.favoritesCount,
      hasUnreadNotifications: widget.hasUnreadNotifications,
      onFavoritesPressed: widget.onOpenFavorites,
      onAddressPressed: widget.onOpenAddressPicker,
      onNotificationsPressed: widget.onOpenNotifications ??
          () => _showMessage(
                AppLocalizations.of(context).home.notificationsUnavailable,
              ),
      onSearchSubmitted: (value) {
        final query = value.trim();
        if (query.isEmpty) return;
        final home = context.read<HomeCubit>();
        Navigator.of(context).push<void>(MaterialPageRoute(
          builder: (_) => HomeStoreSearchPage(home: home, query: query),
        ));
      },
    );
  }

  bool _openingAd = false;

  Future<void> _openAd(HomeAdBanner ad) async {
    final storeId = ad.storeId;
    if (_openingAd || storeId == null || !isCatalogId(storeId)) return;
    _openingAd = true;
    final addresses = context.read<AddressSetupCubit?>();
    final address = addresses?.state.selectedAddress;
    try {
      final details = await sl<GetStoreDetailsUseCase>()(storeId);
      final distance = address == null ? null : await sl<GetStoresUseCase>().deliveryDistance(
        details.store, (latitude: address.latitude, longitude: address.longitude),
      );
      if (!mounted || addresses?.state.selectedAddress != address) return;
      if (distance == null || distance > GetStoresUseCase.maximumDeliveryMeters) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(AppLocalizations.of(context).catalog.storesOutsideDeliveryArea),
        ));
        return;
      }
      final itemId = await sl<HomeAdsRepository>().getAdvertisedItemId(ad);
      if (!mounted) return;
      if (itemId == null || !isCatalogId(itemId)) {
        final ar = AppLocalizations.of(context).locale.languageCode == 'ar';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(ar ? 'الصنف المرتبط بالإعلان غير متاح' : 'The advertised item is unavailable'),
        ));
        return;
      }
      final item = await sl<FindMenuItemUseCase>()(itemId, storeId: storeId);
      if (!mounted || addresses?.state.selectedAddress != address) return;
      if (item == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).cart.loadFailed)),
        );
        return;
      }
      await Navigator.of(context).pushNamed<void>(
        AppRoutes.storeDetails,
        arguments: StoreDetailsArguments(store: details.store, initialItem: item),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).cart.actionFailed)),
      );
    } finally {
      _openingAd = false;
    }
  }

  bool _openingOffer = false;

  Future<void> _openOffer(StoreOffer offer) async {
    if (_openingOffer) return;
    final addresses = context.read<AddressSetupCubit?>();
    final address = addresses?.state.selectedAddress;
    if (address == null) {
      widget.onOpenAddressPicker?.call();
      return;
    }
    _openingOffer = true;
    final l = AppLocalizations.of(context);
    try {
      await sl<GetStoreOfferUseCase>()(offer.id, storeId: offer.storeId);
      final details = await sl<GetStoreDetailsUseCase>()(offer.storeId);
      if (!details.store.isActive ||
          !offer.belongsTo(details.store.id)) {
        if (mounted) _showMessage(l.offers.unavailable);
        return;
      }
      final distance = await sl<GetStoresUseCase>().deliveryDistance(
        details.store, (latitude: address.latitude, longitude: address.longitude),
      );
      if (!mounted || addresses?.state.selectedAddress != address) return;
      if (distance == null || distance > GetStoresUseCase.maximumDeliveryMeters) {
        _showMessage(l.catalog.storesOutsideDeliveryArea);
        return;
      }
      await Navigator.of(context).pushNamed<void>(
        AppRoutes.storeDetails,
        arguments: StoreDetailsArguments(store: details.store),
      );
    } catch (_) {
      if (mounted) _showMessage(l.offers.unavailable);
    } finally {
      _openingOffer = false;
    }
  }

  Widget _buildContent(BuildContext context, HomeState state) {
    final home = AppLocalizations.of(context).home;

    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: homeContentMaxWidth),
              child: Padding(
                padding: _paddingFor(constraints),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    HomePromoBanner(
                      tag: home.promoTag,
                      title: home.promoTitle,
                      highlight: home.promoHighlight,
                      subtitle: home.promoSubtitle,
                      ctaLabel: home.promoCta,
                      onCtaPressed: widget.onBrowseRestaurants,
                      ads: widget.ads,
                      onAdTap: (ad) => unawaited(_openAd(ad)),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    HomeCategories(
                      categories: state.categories,
                      status: state.categoriesStatus,
                      onRetry: context.read<HomeCubit>().retryCategories,
                      onCategoryTap: (category) {
                        unawaited(context
                            .read<HomeCubit>()
                            .loadCategories(forceRefresh: true));
                        AppRouter.pushNamed<void>(
                          context,
                          AppRoutes.storeDiscovery,
                          arguments: StoreDiscoveryArguments(
                            mainCategoryId: category.id,
                            nameAr: category.nameAr,
                            nameEn: category.nameEn,
                          ),
                        );
                      },
                    ),
                    if (state.categoriesFailure != null &&
                        state.categoriesStatus != HomeCategoriesStatus.error)
                      TextButton.icon(
                        key: const Key('home_categories_stale_retry'),
                        onPressed: context.read<HomeCubit>().retryCategories,
                        icon: const Icon(Icons.sync_problem_rounded),
                        label: Text(home.categoriesLoadFailed),
                      ),
                    const SizedBox(height: AppSpacing.xl),
                    HomeRestaurantsSection(
                      restaurants: state.restaurants,
                      status: state.restaurantsStatus,
                      failure: state.restaurantsFailure,
                      onRetry: context.read<HomeCubit>().retryRestaurants,
                      onStoreTap: (store) {
                        AppRouter.pushNamed<void>(
                          context,
                          AppRoutes.storeDetails,
                          arguments: StoreDetailsArguments(store: store),
                        );
                      },
                      onSeeAll: widget.onBrowseRestaurants,
                    ),
                    if (widget.getOffers case final getOffers?)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xl),
                        child: HomeOfferTickets(
                          getOffers: getOffers,
                          onOfferTap: (offer) => unawaited(_openOffer(offer)),
                        ),
                      ),
                    const SizedBox(height: AppSpacing.lg),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Responsive page padding. The horizontal value comes from the same helper
  /// the header uses, so the search field and the sections share one edge.
  EdgeInsets _paddingFor(BoxConstraints constraints) {
    return EdgeInsets.symmetric(
      horizontal: homeHorizontalPadding(constraints.maxWidth),
      vertical: AppSpacing.lg,
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}
