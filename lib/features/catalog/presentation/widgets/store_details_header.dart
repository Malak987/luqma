import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_network_image.dart';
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
    final colors = theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    final phone = store.phoneNumber?.trim();
    final location = StoreLocation.googleMapsUri(
      latitude: store.latitude, longitude: store.longitude, address: store.address,
    );
    final rating = store.averageRating;
    final count = store.ratingsCount;
    final rated = rating != null && rating.isFinite && rating >= 0 &&
        rating <= 5 && count != null && count > 0;

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        child: Material(
          color: colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: colors.border),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  IconButton(
                    key: const Key('store_back'),
                    icon: const Icon(Icons.arrow_back_rounded),
                    tooltip: l10n.common.back,
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const Spacer(),
                  IconButton(
                    key: const Key('store_share'),
                    icon: const Icon(Icons.share_outlined),
                    tooltip: copy.share,
                    onPressed: onShare,
                  ),
                ]),
                Row(children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox.square(
                      dimension: 60,
                      child: AppNetworkImage(
                        url: store.iconUrl,
                        placeholder: const StoreArtworkPlaceholder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: Semantics(
                    header: true,
                    child: Text(arabic ? store.nameAr : store.nameEn,
                        style: theme.textTheme.titleLarge),
                  )),
                ]),
                const SizedBox(height: AppSpacing.sm),
                Wrap(spacing: AppSpacing.md, runSpacing: AppSpacing.xs, children: [
                  _Fact(
                    icon: rated ? Icons.star_rounded : Icons.star_outline_rounded,
                    label: rated ? copy.ratingWithCount(rating, count) : copy.noRatingsYet,
                  ),
                  if (store.deliveryFee != null && store.deliveryFee! >= 0)
                    _Fact(icon: Icons.delivery_dining_outlined,
                        label: copy.deliveryFee(store.deliveryFee!)),
                  if (store.deliveryTimeMinutes != null && store.deliveryTimeMinutes! > 0)
                    _Fact(icon: Icons.schedule_outlined,
                        label: copy.deliveryMinutes(store.deliveryTimeMinutes!)),
                ]),
                if (phone?.isNotEmpty == true || location != null)
                  Wrap(spacing: AppSpacing.sm, children: [
                    if (phone?.isNotEmpty == true)
                      TextButton.icon(
                        onPressed: () => _open(context, Uri(scheme: 'tel', path: phone),
                            copy.phoneOpenFailed),
                        icon: const Icon(Icons.phone_outlined, size: 18),
                        label: Text(phone!, textDirection: TextDirection.ltr),
                      ),
                    if (location != null)
                      TextButton.icon(
                        onPressed: () => _open(context, location, copy.locationOpenFailed),
                        icon: const Icon(Icons.location_on_outlined, size: 18),
                        label: Text(copy.openLocation),
                      ),
                  ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 17),
      const SizedBox(width: AppSpacing.xs),
      Flexible(child: Text(label)),
    ]);
  }
}
