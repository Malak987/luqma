import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/localization/translations/catalog_translations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_sizes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../domain/entities/store.dart';
import '../utils/store_location.dart';

/// A compact, data-driven Store/GetAll card used by Home and discovery.
///
/// Every optional element is omitted instead of being estimated. The optional
/// [promotionBadge] is a presentation slot for a future *real* store promotion
/// response; the current Store API does not supply one.
class StoreCard extends StatelessWidget {
  const StoreCard({
    required this.store,
    required this.onTap,
    this.locationLauncher = launchStoreLocation,
    this.promotionBadge,
    super.key,
  });

  final Store store;
  final VoidCallback onTap;
  final StoreLocationLauncher locationLauncher;
  final Widget? promotionBadge;

  static const List<double> _grayscale = <double>[
    0.2126,
    0.7152,
    0.0722,
    0,
    0,
    0.2126,
    0.7152,
    0.0722,
    0,
    0,
    0.2126,
    0.7152,
    0.0722,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    final copy = AppLocalizations.of(context).catalog;
    final arabic = AppLocalizations.of(context).locale.languageCode == 'ar';
    final name = arabic ? store.nameAr : store.nameEn;
    final locationUri = StoreLocation.googleMapsUri(
      latitude: store.latitude,
      longitude: store.longitude,
      address: store.address,
    );
    final metadata = _metadata(copy, colors);

    Widget artwork = AppNetworkImage(
      url: store.hasUploadedCover ? store.coverImageUrl : null,
      placeholder: const StoreArtworkPlaceholder(),
    );
    if (store.isOpenNow == false) {
      artwork = ColorFiltered(
        colorFilter: const ColorFilter.matrix(_grayscale),
        child: artwork,
      );
    }

    return Semantics(
      container: true,
      button: true,
      label: name,
      child: Material(
        color: colors.surface,
        elevation: 1.5,
        shadowColor: Colors.black.withValues(alpha: .12),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: colors.border),
        ),
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Stack(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(height: 76, child: artwork),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 36),
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(
                              start: 96, end: AppSpacing.xs),
                          child: Row(
                            children: [
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                                  child: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleMedium?.copyWith(
                                          fontWeight: FontWeight.w800)),
                                ),
                              ),
                              if (locationUri != null)
                                IconButton(
                                  key: const Key('store_location_action'),
                                  tooltip: copy.openLocation,
                                  onPressed: () => _openLocation(context, locationUri),
                                  icon: const Icon(Icons.location_on_outlined, size: 20),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  PositionedDirectional(
                    start: AppSpacing.md,
                    top: 35,
                    child: Container(
                      width: 72,
                      height: 72,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                          shape: BoxShape.circle, color: colors.surface),
                      child: ClipOval(
                        child: AppNetworkImage(
                          url: store.iconUrl,
                          placeholder: const StoreArtworkPlaceholder(),
                        ),
                      ),
                    ),
                  ),
                  if (promotionBadge != null)
                    PositionedDirectional(
                      top: AppSpacing.sm,
                      end: AppSpacing.sm,
                      child: promotionBadge!,
                    ),
                ],
              ),
              if (metadata.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  child: SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: AppSpacing.md,
                      runSpacing: AppSpacing.xs,
                      children: metadata,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _metadata(
    CatalogTranslations copy,
    AppSemanticColors colors,
  ) {
    final rating = store.averageRating;
    final ratingsCount = store.ratingsCount;
    final hasRating = rating != null &&
        rating.isFinite &&
        rating >= 0 &&
        rating <= 5 &&
        ratingsCount != null &&
        ratingsCount > 0;
    final deliveryTime = store.deliveryTimeMinutes;
    final hasDeliveryTime = deliveryTime != null && deliveryTime > 0;
    final deliveryFee = store.deliveryFee;
    final hasDeliveryFee = deliveryFee != null && deliveryFee >= 0;

    return <Widget>[
      if (hasDeliveryTime)
        _StoreMetaItem(
          icon: Icons.timer_outlined,
          iconColor: colors.primary,
          text: copy.deliveryMinutes(deliveryTime!),
          semanticsLabel: copy.deliveryMinutes(deliveryTime!),
        ),
      if (hasDeliveryFee)
        _StoreMetaItem(
          icon: Icons.delivery_dining_outlined,
          iconColor: colors.primary,
          text: copy.deliveryFee(deliveryFee!),
          semanticsLabel: copy.deliveryFee(deliveryFee!),
        ),
      if (hasRating)
        _StarRating(
          rating: rating!,
          color: colors.accent,
          semanticsLabel: copy.ratingWithCount(rating, ratingsCount!),
          label: copy.number(double.parse(rating.toStringAsFixed(1))),
        ),
    ];
  }

  Future<void> _openLocation(BuildContext context, Uri uri) async {
    try {
      final launched = await locationLauncher(uri);
      if (!launched && context.mounted) _showLocationFailure(context);
    } catch (_) {
      if (context.mounted) _showLocationFailure(context);
    }
  }

  void _showLocationFailure(BuildContext context) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content:
              Text(AppLocalizations.of(context).catalog.locationOpenFailed),
        ),
      );
  }


}

/// Five stars (full, half or empty) followed by the numeric rating.
class _StarRating extends StatelessWidget {
  const _StarRating({
    required this.rating,
    required this.color,
    required this.semanticsLabel,
    required this.label,
  });

  final double rating;
  final Color color;
  final String semanticsLabel;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    return Semantics(
      label: semanticsLabel,
      child: ExcludeSemantics(
        child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
          for (var i = 0; i < 5; i++)
            Icon(
              rating >= i + 1
                  ? Icons.star_rounded
                  : rating >= i + .5
                      ? Icons.star_half_rounded
                      : Icons.star_outline_rounded,
              size: 16,
              color: color,
            ),
          const SizedBox(width: AppSpacing.xxs),
          Text(label,
              style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.bodyText, fontWeight: FontWeight.w800)),
        ]),
      ),
    );
  }
}

class _StoreMetaItem extends StatelessWidget {
  const _StoreMetaItem({
    required this.icon,
    required this.iconColor,
    required this.text,
    required this.semanticsLabel,
    this.strong = false,
  });

  final IconData icon;
  final Color iconColor;
  final String text;
  final String semanticsLabel;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    return Semantics(
      label: semanticsLabel,
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: AppSizes.iconSmall, color: iconColor),
            const SizedBox(width: AppSpacing.xxs),
            Text(
              text,
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.bodyText,
                fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class StoreArtworkPlaceholder extends StatelessWidget {
  const StoreArtworkPlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    return ColoredBox(
      color: colors.elevatedSurface,
      child: Center(
        child: Icon(
          Icons.restaurant_outlined,
          size: AppSizes.iconLarge,
          color: colors.mutedText,
        ),
      ),
    );
  }
}
