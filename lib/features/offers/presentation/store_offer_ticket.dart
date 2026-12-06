import 'package:flutter/material.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../domain/store_offer.dart';

String offerBenefits(AppLocalizations copy, StoreOffer offer,
    {bool includeDelivery = true}) => [
      if (offer.discountPercentage > 0)
        copy.offers.discount(copy.catalog.number(offer.discountPercentage)),
      if (includeDelivery && offer.isFreeDelivery) copy.offers.freeDelivery,
    ].join(' · ');

class StoreOfferTicket extends StatelessWidget {
  const StoreOfferTicket({required this.offer, required this.onTap, super.key});
  final StoreOffer offer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    final restaurant = offer.storeName(l.offers.ar);
    final title = offer.title(l.offers.ar);
    return ClipPath(
      clipper: const _TicketClipper(),
      child: Material(
        color: colors.iconSurface,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Row(
              children: [
                Icon(Icons.confirmation_number_outlined, color: colors.link),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (restaurant.isNotEmpty)
                        Text(restaurant, style: theme.textTheme.titleSmall),
                      Text(offerBenefits(l, offer),
                        style: theme.textTheme.titleMedium?.copyWith(color: colors.link)),
                      if (title.isNotEmpty)
                        Text(title, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(Icons.arrow_forward_ios_rounded, size: 16, color: colors.link),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TicketClipper extends CustomClipper<Path> {
  const _TicketClipper();

  @override
  Path getClip(Size size) {
    final shape = Path()..addRRect(RRect.fromRectAndRadius(
      Offset.zero & size, const Radius.circular(16),
    ));
    final cutouts = Path()
      ..addOval(Rect.fromCircle(center: Offset(0, size.height / 2), radius: 8))
      ..addOval(Rect.fromCircle(center: Offset(size.width, size.height / 2), radius: 8));
    return Path.combine(PathOperation.difference, shape, cutouts);
  }

  @override
  bool shouldReclip(_TicketClipper oldClipper) => false;
}
