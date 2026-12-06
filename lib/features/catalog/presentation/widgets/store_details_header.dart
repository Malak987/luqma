import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../../../core/widgets/brand_header_surface.dart';
import '../../domain/entities/store.dart';
import '../pages/store_info_page.dart';
import 'store_card.dart';

/// The cover fades behind the burgundy information card and its floating logo.
class StoreDetailsHeader extends StatelessWidget {
  const StoreDetailsHeader({
    required this.store,
    super.key,
  });

  final Store store;

  static const double _coverBody = 236;
  static const double _cardOverlap = 96;
  static const double _logoSize = 76;
  static const double _logoOverhang = 24;
  static const double _cardInset = 14;
  static const double _cardPadding = 16;

  @override
  Widget build(BuildContext context) {
    // The cover is not wrapped in a SafeArea: it grows by the status bar
    // height so the image reaches the very top of the screen.
    final topInset = MediaQuery.paddingOf(context).top;
    final coverHeight = _coverBody + topInset;
    final cardTop = coverHeight - _cardOverlap;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Stack(clipBehavior: Clip.none, children: [
        _StoreCover(store: store, height: coverHeight),
        Padding(
          padding: EdgeInsets.fromLTRB(_cardInset, cardTop, _cardInset, 0),
          child: _StoreInfoCard(store: store),
        ),
        PositionedDirectional(
          start: _cardInset + _cardPadding,
          top: cardTop - _logoOverhang,
          child: IgnorePointer(
            child: _StoreLogo(store: store, size: _logoSize),
          ),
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
    final theme = Theme.of(context);
    final gradient = homeHeaderGradient(theme.brightness);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(fit: StackFit.expand, children: [
        AppNetworkImage(
          url: store.coverImageUrl,
          placeholder: const StoreArtworkPlaceholder(),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0, .34, .74, 1],
              colors: [
                const Color(0x99000000),
                Colors.transparent,
                gradient.last.withValues(alpha: .42),
                theme.scaffoldBackgroundColor,
              ],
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
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colors.elevatedSurface, colors.surface],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.accent.withValues(alpha: .75)),
        boxShadow: const [
          BoxShadow(color: Colors.black26, blurRadius: 16, offset: Offset(0, 6)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: SizedBox.square(
            dimension: size - 12,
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

    final open = store.isOpenNow;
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
        label: rated ? copy.number(double.parse(rating.toStringAsFixed(1))) : copy.noRatingsYet,
        iconColor: colors.accent,
      ),
      _Fact(
        icon: Icons.delivery_dining_outlined,
        label: store.deliveryFee != null && store.deliveryFee! >= 0
            ? copy.deliveryFee(store.deliveryFee!)
            : '—',
      ),
      _Fact(
        icon: Icons.schedule_outlined,
        label:
            store.deliveryTimeMinutes != null && store.deliveryTimeMinutes! > 0
                ? copy.deliveryMinutes(store.deliveryTimeMinutes!)
                : '—',
      ),
    ];

    final cuisines = store.cuisines
        .map((c) => c.localizedName(arabic))
        .whereType<String>()
        .join(' · ');
    final localizedDescription =
        (arabic ? store.descriptionAr : store.descriptionEn)?.trim() ?? '';
    final description =
        localizedDescription.isNotEmpty ? localizedDescription : cuisines;

    void openInfo() => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => StoreInfoPage(store: store),
        ));

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: gradient.last.withValues(alpha: .22),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(24),
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              stops: const [0, .6, 1],
              colors: [gradient.first.withValues(alpha: .76), ...gradient],
            ),
          ),
          child: InkWell(
            onTap: openInfo,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: StoreDetailsHeader._cardPadding,
                vertical: 15,
              ),
              child: Column(children: [
                Row(children: [
                  const SizedBox(
                    width: StoreDetailsHeader._logoSize + AppSpacing.sm,
                    height: StoreDetailsHeader._logoSize -
                        StoreDetailsHeader._logoOverhang,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          arabic ? store.nameAr : store.nameEn,
                          textAlign: TextAlign.start,
                          style: theme.textTheme.headlineSmall?.copyWith(
                              color: Colors.white, fontWeight: FontWeight.w800),
                        ),
                        if (open != null) ...[
                          const SizedBox(height: AppSpacing.xxs),
                          Text(
                            open ? copy.open : copy.closed,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: open ? colors.accent : Colors.white70,
                            ),
                          ),
                        ],
                        if (description.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.xxs),
                          Text(
                            description,
                            textAlign: TextAlign.start,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: Colors.white70),
                          ),
                        ],
                      ],
                    ),
                  ),
                  // Mirrors in RTL so it always points into the page.
                  Icon(
                    Icons.chevron_right,
                    textDirection: Directionality.of(context),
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
    this.iconColor,
  });
  final IconData icon;
  final String label;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(icon, size: 22, color: iconColor ?? Colors.white),
        const SizedBox(height: AppSpacing.xxs),
        Text(label,
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .labelLarge
                ?.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
      ],
    );
  }
}
