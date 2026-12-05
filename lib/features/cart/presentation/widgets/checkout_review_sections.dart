import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../../orders/domain/order_repository.dart';
import '../../../orders/presentation/tracking_surface.dart';
import '../../domain/entities/cart.dart';

class CheckoutMethodsRow extends StatelessWidget {
  const CheckoutMethodsRow({required this.selected, required this.onSelected, super.key});
  final CheckoutMethod selected;
  final ValueChanged<CheckoutMethod>? onSelected;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final method in [CheckoutMethod.delivery, CheckoutMethod.dineIn, CheckoutMethod.pickup])
        Expanded(child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: TrackingSurface(
            color: selected == method ? colors.primary : colors.surface,
            padding: EdgeInsets.zero,
            child: Semantics(selected: selected == method, button: true, child: InkWell(
              onTap: onSelected == null ? null : () => onSelected!(method),
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 11),
                child: Column(children: [
                  Icon(switch (method) {
                    CheckoutMethod.delivery => Icons.delivery_dining_rounded,
                    CheckoutMethod.dineIn => Icons.table_restaurant_outlined,
                    CheckoutMethod.pickup => Icons.shopping_bag_outlined,
                  }, color: selected == method ? colors.onPrimary : colors.link),
                  const SizedBox(height: 5),
                  Text(switch (method) {
                    CheckoutMethod.delivery => l.orders.ar ? 'توصيل' : 'Delivery',
                    CheckoutMethod.dineIn => l.orders.ar ? 'في المطعم' : 'Dine-in',
                    CheckoutMethod.pickup => l.orders.ar ? 'تيك أواي' : 'Pickup',
                  }, textAlign: TextAlign.center,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: selected == method ? colors.onPrimary : colors.bodyText,
                      fontWeight: FontWeight.w700)),
                ]),
              ),
            )),
          ),
        )),
    ]);
  }
}

class CheckoutOrderItems extends StatelessWidget {
  const CheckoutOrderItems({required this.cart, super.key});
  final Cart cart;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    return TrackingSurface(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(l.orders.receipt, style: theme.textTheme.titleMedium),
        for (final line in cart.items) ...[
          Divider(color: colors.divider),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ClipRRect(borderRadius: BorderRadius.circular(10),
              child: SizedBox.square(dimension: 58, child: AppNetworkImage(
                url: line.imageUrl,
                placeholder: ColoredBox(color: colors.iconSurface, child: const Icon(Icons.restaurant)),
              ))),
            const SizedBox(width: 9),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(line.nameFor(l.orders.ar), style: theme.textTheme.titleSmall),
              Text('${l.orders.count(line.quantity)} × ${l.cart.amount(line.unitPrice)}',
                style: theme.textTheme.bodySmall),
              if (line.optionNameFor(l.orders.ar) case final option?) Text(option),
              for (final addon in line.addons) Text(addon.nameFor(l.orders.ar)),
              if (!line.isAvailable || line.isRemoved) Text(l.cart.unavailable),
              Text(l.cart.amount(line.lineTotal), style: theme.textTheme.titleSmall?.copyWith(color: colors.link)),
            ])),
          ]),
        ],
      ]),
    );
  }
}

class CheckoutPromoTicket extends StatelessWidget {
  const CheckoutPromoTicket({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final colors = Theme.of(context).extension<AppSemanticColors>() ?? AppSemanticColors.light;
    return ClipPath(
      clipper: const _TicketClipper(),
      child: ColoredBox(color: colors.iconSurface, child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Row(children: [
          Icon(Icons.confirmation_number_outlined, color: colors.link),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l.cart.promoCode, style: Theme.of(context).textTheme.titleSmall),
            Text(l.cart.promoUnavailable, style: TextStyle(color: colors.mutedText)),
          ])),
        ]),
      )),
    );
  }
}

class _TicketClipper extends CustomClipper<Path> {
  const _TicketClipper();

  @override
  Path getClip(Size size) {
    final shape = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(14)));
    final cutouts = Path()
      ..addOval(Rect.fromCircle(center: Offset(0, size.height / 2), radius: 8))
      ..addOval(Rect.fromCircle(center: Offset(size.width, size.height / 2), radius: 8));
    return Path.combine(PathOperation.difference, shape, cutouts);
  }

  @override
  bool shouldReclip(_TicketClipper oldClipper) => false;
}
