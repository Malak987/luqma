import 'package:flutter/material.dart';
import '../pages/store_info_page.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../../../core/widgets/brand_header_surface.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/store.dart';
import 'store_card.dart';

/// Store page header: the cover runs edge to edge up under the status bar, and
/// the info card below it uses the same burgundy surface as the Home header.
class StoreDetailsHeader extends StatelessWidget {
  const StoreDetailsHeader({
    required this.store,
    super.key,
  });

  final Store store;

  static const double _coverBody = 236;
  static const double _cardOverlap = 64;
  static const double _logoSize = 92;

  @override
  Widget build(BuildContext context) {
    // The cover is not wrapped in a SafeArea: it grows by the status bar
    // height so the image reaches the very top of the screen.
    final topInset = MediaQuery.paddingOf(context).top;
    final coverHeight = _coverBody + topInset;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Stack(children: [
        _StoreCover(store: store, height: coverHeight),
        Padding(
          padding: EdgeInsets.fromLTRB(14, coverHeight - _cardOverlap, 14, 0),
          child: _StoreInfoCard(store: store),
        ),
        PositionedDirectional(
          start: 28,
          top: coverHeight - _cardOverlap - _logoSize / 2 + 4,
          child: IgnorePointer(child: _StoreLogo(store: store, size: _logoSize)),
        ),
        _CoverActions(topInset: topInset),
      ]),
    );
  }
}

class _StoreCover extends StatelessWidget {
  const _StoreCover({required this.store, required this.height});
  final Store store;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(fit: StackFit.expand, children: [
        AppNetworkImage(
          url: store.coverImageUrl,
          placeholder: const StoreArtworkPlaceholder(),
        ),
        // Keeps the status bar icons readable over bright covers.
        const IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: <double>[0, .45],
                colors: <Color>[Color(0x8C000000), Color(0x00000000)],
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _CoverActions extends StatelessWidget {
  const _CoverActions({required this.topInset});
  final double topInset;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PositionedDirectional(
      start: AppSpacing.xs,
      end: AppSpacing.xs,
      top: topInset + AppSpacing.xs,
      child: Row(
        children: [
          IconButton(
            key: const Key('store_back'),
            icon: const Icon(Icons.arrow_back_rounded),
            style: IconButton.styleFrom(
              foregroundColor: Colors.white,
              backgroundColor: Colors.black54,
            ),
            tooltip: l10n.common.back,
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
    );
  }
}

class _StoreLogo extends StatelessWidget {
  const _StoreLogo({required this.store, required this.size});
  final Store store;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    return Material(
      color: colors.surface,
      elevation: 3,
      shadowColor: Colors.black38,
      borderRadius: BorderRadius.circular(22),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: SizedBox.square(
            dimension: size - 8,
            child: AppNetworkImage(
              url: store.iconUrl,
              fit: BoxFit.contain,
              placeholder: const StoreArtworkPlaceholder(),
            ),
          ),
        ),
      ),
    );
  }
}

/// Burgundy container with the name, cuisines and the rating / fee / time
/// facts. Uses [homeHeaderGradient] so it always matches Home.
class _StoreInfoCard extends StatelessWidget {
  const _StoreInfoCard({required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final copy = l10n.catalog;
    final arabic = l10n.locale.languageCode == 'ar';
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    final gradient = homeHeaderGradient(theme.brightness);

    final rating = store.averageRating;
    final count = store.ratingsCount;
    final rated = rating != null &&
        rating.isFinite &&
        rating >= 0 &&
        rating <= 5 &&
        count != null &&
        count > 0;

    final facts = <Widget>[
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
        label:
            store.deliveryTimeMinutes != null && store.deliveryTimeMinutes! > 0
                ? copy.deliveryMinutes(store.deliveryTimeMinutes!)
                : '—',
        alignment: CrossAxisAlignment.end,
      ),
    ];

    final cuisines = store.cuisines
        .map((c) => c.localizedName(arabic))
        .whereType<String>()
        .join(' · ');
    final description = cuisines.isNotEmpty
        ? cuisines
        : (arabic ? store.descriptionAr : store.descriptionEn);

    void openInfo() => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => StoreInfoPage(store: store),
        ));

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: gradient.last.withValues(alpha: .38),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: gradient,
            ),
          ),
          child: InkWell(
            onTap: openInfo,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
              child: Column(children: [
                Row(children: [
                  const SizedBox(width: 100, height: 56),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          arabic ? store.nameAr : store.nameEn,
                          style: theme.textTheme.headlineSmall?.copyWith(
                              color: Colors.white, fontWeight: FontWeight.w800),
                        ),
                        if (description?.isNotEmpty == true)
                          Text(
                            description!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: Colors.white70),
                          ),
                      ],
                    ),
                  ),
                  // Mirrors in RTL so it always points into the page.
                  Icon(
                    arabic
                        ? Icons.arrow_back_ios_new_rounded
                        : Icons.arrow_forward_ios_rounded,
                    size: 18,
                    color: Colors.white,
                  ),
                ]),
                const Divider(height: 32, color: Colors.white24),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final fact in facts) Expanded(child: fact),
                ]),
              ]),
            ),
          ),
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
        : alignment == CrossAxisAlignment.end
            ? TextAlign.end
            : TextAlign.start;
    return Column(
      crossAxisAlignment: alignment,
      children: [
        Icon(icon, size: 22, color: iconColor ?? Colors.white),
        const SizedBox(height: AppSpacing.xxs),
        Text(label,
            textAlign: textAlign,
            style: Theme.of(context)
                .textTheme
                .labelLarge
                ?.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
      ],
    );
  }
}
