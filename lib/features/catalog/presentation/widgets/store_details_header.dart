import 'package:flutter/material.dart';
import '../pages/store_info_page.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/store.dart';
import 'store_card.dart';

class StoreDetailsHeader extends StatelessWidget {
  const StoreDetailsHeader({
    required this.store,
    required this.onShare,
    super.key,
  });

  final Store store;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final copy = l10n.catalog;
    final arabic = l10n.locale.languageCode == 'ar';
    final theme = Theme.of(context);
    final colors = theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    final rating = store.averageRating;
    final count = store.ratingsCount;
    final rated = rating != null && rating.isFinite && rating >= 0 &&
        rating <= 5 && count != null && count > 0;

    final facts = [
      _Fact(
        icon: rated ? Icons.star_rounded : Icons.star_outline_rounded,
        label: rated ? copy.ratingWithCount(rating, count) : copy.noRatingsYet,
        alignment: CrossAxisAlignment.start,
        iconColor: colors.accent,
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

    final cuisines = store.cuisines.map((c) => c.localizedName(arabic)).whereType<String>().join(' · ');
    final description = cuisines.isNotEmpty ? cuisines : (arabic ? store.descriptionAr : store.descriptionEn);
    void openInfo() => Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => StoreInfoPage(store: store),
    ));

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Stack(children: [
          SizedBox(height: 162, width: double.infinity, child: AppNetworkImage(
            url: store.coverImageUrl, placeholder: const StoreArtworkPlaceholder(),
          )),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 128, 14, 0),
            child: Material(
              color: colors.surface, elevation: 3, shadowColor: Colors.black26,
              borderRadius: BorderRadius.circular(20), clipBehavior: Clip.antiAlias,
              child: InkWell(onTap: openInfo, child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                child: Column(children: [
                  Row(children: [
                    const SizedBox(width: 78, height: 40),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(arabic ? store.nameAr : store.nameEn, style: theme.textTheme.titleLarge),
                      if (description?.isNotEmpty == true)
                        Text(description!, maxLines: 2, overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall),
                    ])),
                    Icon(Icons.arrow_forward_ios, size: 18, color: colors.link),
                  ]),
                  const Divider(height: 24),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final fact in facts) Expanded(child: fact),
                  ]),
                ]),
              )),
            ),
          ),
          PositionedDirectional(start: 28, top: 108, child: IgnorePointer(
            child: Material(color: colors.surface, elevation: 2, shadowColor: Colors.black26,
              borderRadius: BorderRadius.circular(16), child: Padding(
                padding: const EdgeInsets.all(3), child: ClipRRect(
                  borderRadius: BorderRadius.circular(13), child: SizedBox.square(
                    dimension: 62, child: AppNetworkImage(url: store.iconUrl,
                      fit: BoxFit.contain, placeholder: const StoreArtworkPlaceholder()),
                  ),
                ),
              ),
            ),
          )),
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
    this.iconColor,
  });
  final IconData icon;
  final String label;
  final CrossAxisAlignment alignment;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final textAlign = alignment == CrossAxisAlignment.center
        ? TextAlign.center
        : alignment == CrossAxisAlignment.end ? TextAlign.end : TextAlign.start;
    return Column(
      crossAxisAlignment: alignment,
      children: [
        Icon(icon, size: 17, color: iconColor ?? Theme.of(context).colorScheme.onSurface),
        const SizedBox(height: AppSpacing.xxs),
        Text(label, textAlign: textAlign,
            style: Theme.of(context).textTheme.labelMedium),
      ],
    );
  }
}
