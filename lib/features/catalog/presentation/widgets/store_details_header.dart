import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../../../core/widgets/brand_header_surface.dart';
import '../../domain/entities/store.dart';
import '../utils/store_location.dart';
import 'store_card.dart';

class StoreDetailsHeader extends StatelessWidget {
  const StoreDetailsHeader({
    required this.store,
    required this.onShare,
    super.key,
  });

  final Store store;
  final VoidCallback onShare;

  Future<void> _open(BuildContext context, Uri uri, String failureMessage) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // The platform may lack a handler for the selected action.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(failureMessage),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final copy = l10n.catalog;
    final arabic = l10n.locale.languageCode == 'ar';
    final theme = Theme.of(context);
    final phone = store.phoneNumber?.trim();
    final location = StoreLocation.googleMapsUri(
      latitude: store.latitude, longitude: store.longitude, address: store.address,
    );
    final rating = store.averageRating;
    final count = store.ratingsCount;
    final rated = rating != null && rating.isFinite && rating >= 0 &&
        rating <= 5 && count != null && count > 0;

    final facts = [
      _Fact(
        icon: rated ? Icons.star_rounded : Icons.star_outline_rounded,
        label: rated ? copy.ratingWithCount(rating, count) : copy.noRatingsYet,
        alignment: CrossAxisAlignment.start,
        iconColor: const Color(0xFFF0CB8D),
      ),
      _Fact(
        icon: Icons.delivery_dining_outlined,
        label: store.deliveryFee != null && store.deliveryFee! >= 0
            ? copy.deliveryFee(store.deliveryFee!)
            : '—',
        alignment: CrossAxisAlignment.center,
      ),
      _Fact(
        icon: Icons.schedule_outlined,
        label: store.deliveryTimeMinutes != null && store.deliveryTimeMinutes! > 0
            ? copy.deliveryMinutes(store.deliveryTimeMinutes!)
            : '—',
        alignment: CrossAxisAlignment.end,
      ),
    ];

    final description = (arabic ? store.descriptionAr : store.descriptionEn)?.trim();
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        child: Stack(
          children: [
            PositionedDirectional(
              start: 0,
              end: 0,
              top: 0,
              height: 124,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    AppNetworkImage(
                      url: store.coverImageUrl,
                      placeholder: const StoreArtworkPlaceholder(),
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.center,
                          colors: [Colors.black54, Colors.transparent],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 104),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: BrandHeaderSurface(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 3),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(11),
                              child: SizedBox.square(
                                dimension: 52,
                                child: AppNetworkImage(
                                  url: store.iconUrl,
                                  placeholder: const StoreArtworkPlaceholder(),
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Semantics(
                                    header: true,
                                    child: Text(
                                      arabic ? store.nameAr : store.nameEn,
                                      style: theme.textTheme.titleLarge?.copyWith(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  if (description?.isNotEmpty == true)
                                    Text(
                                      description!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: Colors.white.withValues(alpha: .85),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final fact in facts) Expanded(child: fact),
                          ],
                        ),
                        if (phone?.isNotEmpty == true || location != null) ...[
                          const Divider(height: AppSpacing.sm, color: Colors.white24),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            children: [
                              if (phone?.isNotEmpty == true)
                                TextButton.icon(
                                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                                  onPressed: () => _open(
                                    context,
                                    Uri(scheme: 'tel', path: phone),
                                    copy.phoneOpenFailed,
                                  ),
                                  icon: const Icon(Icons.phone_outlined, size: 17),
                                  label: Text(phone!, textDirection: TextDirection.ltr),
                                ),
                              if (location != null)
                                TextButton.icon(
                                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                                  onPressed: () => _open(context, location, copy.locationOpenFailed),
                                  icon: const Icon(Icons.location_on_outlined, size: 17),
                                  label: Text(copy.openLocation),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            PositionedDirectional(
              start: AppSpacing.xs,
              end: AppSpacing.xs,
              top: AppSpacing.xs,
              child: Row(
                children: [
                  IconButton(
                    key: const Key('store_back'),
                    icon: const Icon(Icons.arrow_back_rounded),
                    style: IconButton.styleFrom(
                      foregroundColor: Colors.white, backgroundColor: Colors.black54,
                    ),
                    tooltip: l10n.common.back,
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const Spacer(),
                  IconButton(
                    key: const Key('store_share'),
                    icon: const Icon(Icons.share_outlined),
                    style: IconButton.styleFrom(
                      foregroundColor: Colors.white, backgroundColor: Colors.black54,
                    ),
                    tooltip: copy.share,
                    onPressed: onShare,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({
    required this.icon,
    required this.label,
    required this.alignment,
    this.iconColor = Colors.white,
  });
  final IconData icon;
  final String label;
  final CrossAxisAlignment alignment;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    final textAlign = alignment == CrossAxisAlignment.center
        ? TextAlign.center
        : alignment == CrossAxisAlignment.end ? TextAlign.end : TextAlign.start;
    return Column(
      crossAxisAlignment: alignment,
      children: [
        Icon(icon, size: 17, color: iconColor),
        const SizedBox(height: AppSpacing.xxs),
        Text(label, textAlign: textAlign,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(color: Colors.white)),
      ],
    );
  }
}
