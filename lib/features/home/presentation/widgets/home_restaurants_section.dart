
import 'package:flutter/material.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../catalog/domain/repositories/store_route_distance.dart';
import '../../../../core/localization/translations/home_translations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_sizes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../catalog/domain/entities/store.dart';
import '../../../catalog/presentation/widgets/store_card.dart';
import '../cubit/home_state.dart';
import '../utils/home_layout.dart';
import 'home_section.dart';

class HomeRestaurantsSection extends StatelessWidget {
  const HomeRestaurantsSection({
    required this.restaurants,
    this.status = HomeRestaurantsStatus.success,
    this.onRetry,
    this.failure,
    this.onStoreTap,
    this.onSeeAll,
    this.hasActiveOffers,
    super.key,
  });

  final List<Store> restaurants;
  final HomeRestaurantsStatus status;
  final Failure? failure;
  final VoidCallback? onRetry;
  final ValueChanged<Store>? onStoreTap;
  final VoidCallback? onSeeAll;

  /// Returns true only when the store has at least one active offer.
  ///
  /// Keep null until the offers API is integrated.
  final bool Function(Store store)? hasActiveOffers;

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).home;

    return HomeSection(
      title: copy.restaurantsTitle,
      subtitle: copy.restaurantsSubtitle,
      seeAllLabel: copy.seeAll,
      onSeeAll: onSeeAll,
      child: _content(context, copy),
    );
  }

  Widget _content(BuildContext context, HomeTranslations copy) {
    switch (status) {
      case HomeRestaurantsStatus.initial:
      case HomeRestaurantsStatus.loading:
        final theme = Theme.of(context);
        final colors =
            theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;

        final reduceMotion = MediaQuery.of(context).disableAnimations ||
            MediaQuery.of(context).accessibleNavigation;

        return Card(
          key: const Key('home_restaurants_loading'),
          color: colors.surface,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Center(
              child: reduceMotion
                  ? Semantics(
                liveRegion: true,
                label: copy.restaurantsLoading,
                child: Icon(
                  Icons.hourglass_empty_rounded,
                  color: colors.primary,
                  size: AppSizes.iconMedium,
                ),
              )
                  : CircularProgressIndicator(
                color: theme.colorScheme.primary,
                semanticsLabel: copy.restaurantsLoading,
              ),
            ),
          ),
        );

      case HomeRestaurantsStatus.error:
        return HomeSectionPlaceholder(
          key: const Key('home_restaurants_error'),
          icon: Icons.cloud_off_outlined,
          message: failure is StoreRouteFailure
              ? AppLocalizations.of(context).catalog.storeRoutesUnavailable
              : copy.restaurantsLoadFailed,
          action: SizedBox(
            width: 220,
            child: AppButton(
              key: const Key('home_restaurants_retry'),
              text: copy.retry,
              onPressed: onRetry,
            ),
          ),
        );

      case HomeRestaurantsStatus.unavailable:
        return HomeSectionPlaceholder(
          key: const Key('home_restaurants_unavailable'),
          icon: Icons.storefront_outlined,
          message: copy.restaurantsCategoryUnavailable,
        );

      case HomeRestaurantsStatus.empty:
      case HomeRestaurantsStatus.success:
        if (restaurants.isEmpty) {
          return HomeSectionPlaceholder(
            key: const Key('home_restaurants_empty'),
            icon: Icons.restaurant_outlined,
            message: AppLocalizations.of(context).catalog.storesOutsideDeliveryArea,
          );
        }

        return _RestaurantLayout(
          restaurants: restaurants,
          onStoreTap: onStoreTap,
          onShowMore: onSeeAll,
          hasActiveOffers: hasActiveOffers,
        );
    }
  }
}

/// Three cards, one per row, followed by the optional "Show more" button.
class _RestaurantLayout extends StatelessWidget {
  const _RestaurantLayout({
    required this.restaurants,
    this.onStoreTap,
    this.onShowMore,
    this.hasActiveOffers,
  });

  static const int _maxCards = 3;

  final List<Store> restaurants;
  final ValueChanged<Store>? onStoreTap;
  final VoidCallback? onShowMore;
  final bool Function(Store store)? hasActiveOffers;

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).home;
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;

    final shown = restaurants.take(_maxCards).toList(growable: false);

    return Column(
      key: const Key('home_restaurants_results'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < shown.length; i++) ...[
          if (i > 0) const SizedBox(height: AppSpacing.md),
          StoreCard(
            store: shown[i],
            onTap: () => onStoreTap?.call(shown[i]),
            promotionBadge: hasActiveOffers?.call(shown[i]) == true
                ? _OfferPill(isArabic: AppLocalizations.of(context).locale.languageCode == 'ar')
                : null,
          ),
        ],
        if (onShowMore != null) ...[
          const SizedBox(height: AppSpacing.md),
          OutlinedButton(
            key: const Key('home_restaurants_show_more'),
            onPressed: onShowMore,
            style: OutlinedButton.styleFrom(
              foregroundColor: colors.primary,
              minimumSize: const Size.fromHeight(48),
              shape: const StadiumBorder(),
              side: BorderSide(
                color: colors.primary.withValues(alpha: .5),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  copy.showMore,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: AppSpacing.xxs),
                const Icon(
                  Icons.arrow_forward_rounded,
                  size: 18,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _OfferPill extends StatelessWidget {
  const _OfferPill({
    required this.isArabic,
  });

  final bool isArabic;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.primary,
        borderRadius: AppRadius.pillRadius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .16),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.local_offer_outlined,
              color: Colors.white,
              size: 13,
            ),
            const SizedBox(width: AppSpacing.xxs),
            Text(
              isArabic ? 'عروض متاحة' : 'Offers available',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
