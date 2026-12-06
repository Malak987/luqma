import 'package:flutter/material.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../domain/store_offer.dart';

class StoreOfferTicket extends StatelessWidget {
  const StoreOfferTicket({
    required this.offer,
    required this.onTap,
    this.includeDelivery = true,
    this.selected,
    this.actionLabel,
    this.savingLabel,
    super.key,
  });

  final StoreOffer offer;
  final VoidCallback? onTap;
  final bool includeDelivery;
  final bool? selected;
  final String? actionLabel, savingLabel;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    final restaurant = offer.storeName(l.offers.ar);
    final title = offer.title(l.offers.ar);
    final days = (offer.endsAt.difference(DateTime.now()).inSeconds / 86400).ceil();
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final freeDelivery = includeDelivery && offer.isFreeDelivery;

    return LayoutBuilder(builder: (context, constraints) {
      final stub = (constraints.maxWidth * .30).clamp(70.0, 112.0).toDouble();
      final seam = isRtl ? constraints.maxWidth - stub : stub;
      return Semantics(
        selected: selected,
        child: ClipPath(
          clipper: _TicketClipper(seam),
          child: Material(
            color: colors.primary,
            child: InkWell(
              onTap: onTap,
              child: CustomPaint(
                foregroundPainter: _TicketSeam(seam, colors.accent),
                child: Row(
                  children: [
                    SizedBox(
                      width: stub,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Column(
                          children: [
                            Icon(Icons.local_offer_outlined, color: colors.accent),
                            const SizedBox(height: 4),
                            Text(
                              offer.discountPercentage > 0
                                  ? l.offers.percent(l.catalog.number(offer.discountPercentage))
                                  : l.offers.freeDelivery,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.titleLarge?.copyWith(
                                color: colors.onPrimary, fontWeight: FontWeight.w900),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Expanded(child: Text(
                                title.isEmpty ? restaurant : title,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: colors.onPrimary, fontWeight: FontWeight.w800),
                              )),
                              const SizedBox(width: 6),
                              Icon(
                                selected == null ? Icons.chevron_right
                                    : selected! ? Icons.check_circle : Icons.radio_button_unchecked,
                                textDirection: Directionality.of(context),
                                color: colors.onPrimary,
                                size: 19,
                              ),
                            ]),
                            if (restaurant.isNotEmpty && title.isNotEmpty)
                              Text(restaurant, style: TextStyle(color: colors.onPrimary)),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                if (actionLabel case final label?) _TicketTag(label, colors),
                                if (savingLabel case final label?) _TicketTag(label, colors),
                                if (days > 0)
                                  _TicketTag(l.offers.daysLeft(l.catalog.number(days)), colors),
                                if (offer.remainingUsage case final remaining?)
                                  _TicketTag(l.offers.usesLeft(l.catalog.number(remaining)), colors),
                                if (freeDelivery && offer.discountPercentage > 0)
                                  _TicketTag(l.offers.freeDelivery, colors),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    });
  }
}

class _TicketTag extends StatelessWidget {
  const _TicketTag(this.label, this.colors);
  final String label;
  final AppSemanticColors colors;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: colors.onPrimary.withValues(alpha: .13),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      child: Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: colors.onPrimary,
      )),
    ),
  );
}

class _TicketClipper extends CustomClipper<Path> {
  const _TicketClipper(this.seam);
  final double seam;

  @override
  Path getClip(Size size) {
    final shape = Path()..addRRect(RRect.fromRectAndRadius(
      Offset.zero & size, const Radius.circular(18),
    ));
    final cutouts = Path()
      ..addOval(Rect.fromCircle(center: Offset(seam, 0), radius: 7))
      ..addOval(Rect.fromCircle(center: Offset(seam, size.height), radius: 7));
    return Path.combine(PathOperation.difference, shape, cutouts);
  }

  @override
  bool shouldReclip(_TicketClipper oldClipper) => seam != oldClipper.seam;
}

class _TicketSeam extends CustomPainter {
  const _TicketSeam(this.seam, this.color);
  final double seam;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color..strokeWidth = 1;
    for (var y = 10.0; y < size.height - 10; y += 9) {
      canvas.drawLine(Offset(seam, y), Offset(seam, y + 4), paint);
    }
  }

  @override
  bool shouldRepaint(_TicketSeam oldDelegate) =>
      seam != oldDelegate.seam || color != oldDelegate.color;
}
