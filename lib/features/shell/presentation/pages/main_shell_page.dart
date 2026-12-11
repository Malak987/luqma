import 'package:shared_preferences/shared_preferences.dart';
import '../../../../app/startup_home_preparation.dart';
import '../../../offers/domain/store_offers_repository.dart';
import '../../../../core/storage/secure_storage_service.dart';
import '../../../cart/presentation/cubit/cart_bookmarks_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/notifications/notification_tap_router.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../account/presentation/pages/account_page.dart';
import '../../../address/domain/entities/address.dart';
import '../../../address/presentation/cubit/address_setup_cubit.dart';
import '../../../address/presentation/cubit/address_setup_state.dart';
import '../../../address/presentation/utils/address_summary.dart';
import '../../../address/presentation/widgets/address_manager_sheet.dart';
import '../../../cart/presentation/cubit/cart_cubit.dart';
import '../../../cart/presentation/cubit/cart_state.dart';
import '../../../cart/presentation/pages/cart_page.dart';
import '../../../catalog/presentation/utils/delivery_store_origin.dart';
import '../../../favorites/presentation/cubit/favorites_cubit.dart';
import '../../../favorites/presentation/cubit/favorites_state.dart';
import '../../../favorites/presentation/pages/favorites_page.dart';
import '../../../home/domain/entities/home_ad_banner.dart';
import '../../../home/presentation/cubit/home_ads_cubit.dart';
import '../../../home/presentation/cubit/home_ads_state.dart';
import '../../../home/presentation/cubit/home_cubit.dart';
import '../../../home/presentation/pages/home_page.dart';
import '../../../restaurants/presentation/pages/restaurants_tab.dart';
import '../cubit/main_shell_cubit.dart';
import '../cubit/main_shell_state.dart';
import '../widgets/app_bottom_nav_bar.dart';

/// The authenticated app shell. It owns the persistent bottom navigation bar
/// and one navigator per tab, so the bar stays visible on every page: tab
/// roots, the stores of a category, and a store's menu are all pushed inside
/// the tab's own navigator, never over the bar.
///
/// Tabs live in an [IndexedStack]: switching keeps each tab's pages, scroll
/// position and loaded data. Tapping the selected tab again returns to its
/// root page.
class MainShellPage extends StatelessWidget {
  const MainShellPage({this.preparedHome, super.key});

  final StartupHomeSession? preparedHome;

  @override
  Widget build(BuildContext context) {
    final prepared = preparedHome;
    return MultiBlocProvider(
      providers: <BlocProvider<dynamic>>[
        BlocProvider<MainShellCubit>(create: (_) => sl<MainShellCubit>()),
        if (prepared != null)
          BlocProvider<HomeCubit>.value(value: prepared.home)
        else
          BlocProvider<HomeCubit>(create: (context) {
            final home = sl<HomeCubit>();
            final addresses = context.read<AddressSetupCubit?>();
            if (addresses != null) {
              home.setDeliveryOrigin(addresses.state.selectedAddress.storeOrigin);
            }
            return home;
          }),
        if (prepared != null)
          BlocProvider<HomeAdsCubit>.value(value: prepared.ads)
        else
          BlocProvider<HomeAdsCubit>(create: (_) => sl<HomeAdsCubit>()..load()),
        BlocProvider<CartBookmarksCubit>(create: (_) => CartBookmarksCubit(
            sl<SharedPreferences>(), sl<SecureStorageService>().getUserId)..load()),
        if (prepared?.cart case final cart?)
          BlocProvider<CartCubit>.value(value: cart)
        else
          BlocProvider<CartCubit>(create: (_) => sl<CartCubit>()..load()),
        BlocProvider<FavoritesCubit>(
          create: (_) => sl<FavoritesCubit>()..load(),
        ),
      ],
      child: context.read<AddressSetupCubit?>() == null
          ? _MainShellView(preparedHome: prepared)
          : BlocListener<AddressSetupCubit, AddressSetupState>(
              listenWhen: (before, after) =>
                  before.selectedAddress.storeOrigin != after.selectedAddress.storeOrigin,
              listener: (context, state) => context.read<HomeCubit>()
                  .setDeliveryOrigin(state.selectedAddress.storeOrigin),
              child: _MainShellView(preparedHome: prepared),
            ),
    );
  }
}

class _MainShellView extends StatefulWidget {
  const _MainShellView({this.preparedHome});

  final StartupHomeSession? preparedHome;

  @override
  State<_MainShellView> createState() => _MainShellViewState();
}

class _MainShellViewState extends State<_MainShellView> {
  bool _accountVisited = false;
  bool _restaurantsVisited = false;
  VoidCallback? _detachNotificationNavigation;

  @override
  void initState() {
    super.initState();
    if (!sl.isRegistered<NotificationTapRouter>()) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _navigatorKeys[MainShellTab.home]?.currentState == null) return;
      _detachNotificationNavigation = sl<NotificationTapRouter>().attach(_openNotification);
    });
  }

  @override
  void dispose() {
    _detachNotificationNavigation?.call();
    super.dispose();
  }

  void _openNotification(RouteSettings? route) {
    if (!mounted) return;
    final navigator = _navigatorKeys[MainShellTab.home]?.currentState;
    if (navigator == null) return;
    context.read<MainShellCubit>().goHome();
    if (route?.name case final name?) {
      navigator.pushNamed<void>(name, arguments: route!.arguments);
    } else {
      navigator.popUntil((entry) => entry.isFirst);
    }
  }

  final Map<MainShellTab, GlobalKey<NavigatorState>> _navigatorKeys =
      <MainShellTab, GlobalKey<NavigatorState>>{
    for (final tab in MainShellTab.values)
      tab: GlobalKey<NavigatorState>(debugLabel: 'shell_${tab.name}'),
  };

  /// Back goes to the previous page of the current tab first, then to Home,
  /// and only then leaves the shell.
  Future<void> _handleBack(MainShellState state) async {
    final navigator = _navigatorKeys[state.tab]?.currentState;
    if (navigator != null && await navigator.maybePop()) return;
    if (!mounted) return;
    if (!state.isHome) {
      context.read<MainShellCubit>().goHome();
      return;
    }
    final root = Navigator.of(context);
    if (root.canPop()) {
      root.pop();
    } else {
      await SystemNavigator.pop();
    }
  }

  void _onTabSelected(MainShellTab tab, MainShellState state) {
    if (tab == state.tab) {
      _navigatorKeys[tab]?.currentState?.popUntil((route) => route.isFirst);
      if (tab == MainShellTab.cart) {
        context.read<CartCubit>().refresh(force: true);
      } else if (tab == MainShellTab.favorites) {
        context.read<FavoritesCubit>().refreshIfStale();
      }
      return;
    }
    context.read<MainShellCubit>().selectTab(tab);
    if (tab == MainShellTab.cart) {
      context.read<CartCubit>().refresh();
    } else if (tab == MainShellTab.favorites) {
      context.read<FavoritesCubit>().refreshIfStale();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    final cubit = context.read<MainShellCubit>();

    return BlocBuilder<MainShellCubit, MainShellState>(
      builder: (context, state) {
        if (state.tab == MainShellTab.account) _accountVisited = true;
        if (state.tab == MainShellTab.restaurants) _restaurantsVisited = true;
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _handleBack(state);
          },
          child: Scaffold(
            backgroundColor: colors.background,
            body: IndexedStack(
              index: state.index,
              children: <Widget>[
                _TabNavigator(
                  navigatorKey: _navigatorKeys[MainShellTab.home]!,
                  root: _HomeTabRoot(
                    preparedHome: widget.preparedHome,
                    onBrowseRestaurants: () =>
                        cubit.selectTab(MainShellTab.restaurants),
                    onOpenFavorites: () =>
                        _onTabSelected(MainShellTab.favorites, state),
                  ),
                ),
                if (_restaurantsVisited)
                  _TabNavigator(
                    navigatorKey: _navigatorKeys[MainShellTab.restaurants]!,
                    root: const RestaurantsTab(),
                  )
                else
                  const SizedBox.shrink(),
                _TabNavigator(
                  navigatorKey: _navigatorKeys[MainShellTab.cart]!,
                  root: CartPage(
                    onBrowseRestaurants: () =>
                        _onTabSelected(MainShellTab.restaurants, state),
                  ),
                ),
                _TabNavigator(
                  navigatorKey: _navigatorKeys[MainShellTab.favorites]!,
                  root: FavoritesPage(
                    onBack: cubit.goHome,
                    onBrowseRestaurants: () =>
                        _onTabSelected(MainShellTab.restaurants, state),
                  ),
                ),
                if (_accountVisited) _TabNavigator(
                  navigatorKey: _navigatorKeys[MainShellTab.account]!,
                  root: AccountPage(onFavorites: () => _onTabSelected(MainShellTab.favorites, state)),
                ) else const SizedBox.shrink(),
              ],
            ),
            bottomNavigationBar: BlocSelector<CartCubit, CartState, int>(
              selector: (cart) => cart.badgeQuantity,
              builder: (context, cartCount) => AppBottomNavBar(
                // Favorites remains reachable from Home, without adding a
                // fifth destination to the user's requested navigation.
                currentTab: state.tab == MainShellTab.favorites
                    ? MainShellTab.home
                    : state.tab,
                onSelected: (tab) => _onTabSelected(tab, state),
                items: <AppNavItem>[
                  AppNavItem(
                    tab: MainShellTab.home,
                    icon: Icons.home_rounded,
                    label: l10n.navigation.home,
                  ),
                  AppNavItem(
                    tab: MainShellTab.restaurants,
                    icon: Icons.storefront_rounded,
                    label: l10n.navigation.restaurants,
                  ),
                  AppNavItem(
                    tab: MainShellTab.cart,
                    icon: Icons.shopping_cart_outlined,
                    label: l10n.navigation.cart,
                    badgeCount: cartCount,
                  ),
                  AppNavItem(
                    tab: MainShellTab.account,
                    icon: Icons.person_outline_rounded,
                    label: l10n.navigation.account,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Home as the shell sees it.
///
/// The shell already owns the favourites cubit and sits under the address gate,
/// so it feeds Home the header state and the address flow. Home stays a pure
/// view: no cubit lookups, no navigation knowledge.
class _HomeTabRoot extends StatelessWidget {
  const _HomeTabRoot({
    this.preparedHome,
    required this.onBrowseRestaurants,
    required this.onOpenFavorites,
  });

  final StartupHomeSession? preparedHome;
  final VoidCallback onBrowseRestaurants;
  final VoidCallback onOpenFavorites;

  @override
  Widget build(BuildContext context) {
    final arabic = AppLocalizations.of(context).locale.languageCode == 'ar';

    // Each selector subscribes the header to exactly one value, so a cart or
    // catalog change never rebuilds the Home page.
    return BlocSelector<FavoritesCubit, FavoritesState, int>(
      selector: (cubit) => cubit.badgeCount,
      builder: (context, favoritesCount) {
        return BlocSelector<AddressSetupCubit, AddressSetupState, Address?>(
          selector: (cubit) => cubit.selectedAddress,
          builder: (context, address) {
            return BlocSelector<HomeAdsCubit, HomeAdsState, List<HomeAdBanner>>(
              selector: (cubit) => cubit.status == HomeAdsStatus.ready
                  ? cubit.ads
                  : const <HomeAdBanner>[],
              builder: (context, ads) {
                return HomePage(
                  onBrowseRestaurants: onBrowseRestaurants,
                  onOpenFavorites: onOpenFavorites,
                  favoritesCount: favoritesCount,
                  ads: ads,
                  alreadyPrepared: preparedHome != null,
                  preparedOffers: preparedHome?.takeOffers,
                  getOffers: sl.isRegistered<GetStoreOffersUseCase>()
                      ? sl<GetStoreOffersUseCase>() : null,
                  deliveryAddress: address == null
                      ? null
                      : addressSummaryLine(address, arabic: arabic),
                  onOpenAddressPicker: () => showAddressManagerSheet(context),
                );
              },
            );
          },
        );
      },
    );
  }
}

/// One tab's own [Navigator]. Its first page is [root]; every other named
/// route goes through the app router, so existing `AppRouter.pushNamed` calls
/// keep working and now open inside the tab, under the navigation bar.
class _TabNavigator extends StatelessWidget {
  const _TabNavigator({required this.navigatorKey, required this.root});

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget root;

  @override
  Widget build(BuildContext context) {
    // Several navigators must not share the app's single HeroController.
    return HeroControllerScope.none(
      child: Navigator(
        key: navigatorKey,
        onGenerateRoute: (settings) {
          if (settings.name == Navigator.defaultRouteName) {
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => root,
            );
          }
          return AppRouter.onGenerateRoute(settings);
        },
      ),
    );
  }
}
