import '../../../offers/domain/store_offer.dart';
import '../../../offers/presentation/store_offer_ticket.dart';
import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../../orders/domain/order_repository.dart';
import '../../../orders/presentation/tracking_surface.dart';
import '../../domain/entities/cart.dart';

class CheckoutMethodsRow extends StatelessWidget {
  const CheckoutMethodsRow({required this.selected, required this.onSelected,
      this.available = CheckoutMethod.values, super.key});
  final CheckoutMethod? selected;
  final ValueChanged<CheckoutMethod>? onSelected;
  final Iterable<CheckoutMethod> available;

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
            child: Semantics(selected: selected == method, button: true,
              enabled: onSelected != null && available.contains(method), child: InkWell(
              key: ValueKey('checkout_method_${method.name}'),
              onTap: onSelected == null || !available.contains(method)
                  ? null : () => onSelected!(method),
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
                child: Column(children: [
                  Icon(switch (method) {
                    CheckoutMethod.delivery => Icons.delivery_dining_rounded,
                    CheckoutMethod.dineIn => Icons.table_restaurant_outlined,
                    CheckoutMethod.pickup => Icons.shopping_bag_outlined,
                  }, size: 20, color: selected == method ? colors.onPrimary
                      : available.contains(method) ? colors.link : colors.mutedText),
                  const SizedBox(height: 5),
                  Text(switch (method) {
                    CheckoutMethod.delivery => l.orders.ar ? 'توصيل' : 'Delivery',
                    CheckoutMethod.dineIn => l.orders.ar ? 'في المطعم' : 'Dine-in',
                    CheckoutMethod.pickup => l.orders.ar ? 'تيك أواي' : 'Pickup',
                  }, textAlign: TextAlign.center,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: selected == method ? colors.onPrimary
                          : available.contains(method) ? colors.bodyText : colors.mutedText,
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
              child: SizedBox.square(dimension: 50, child: AppNetworkImage(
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

class CheckoutOfferPicker extends StatelessWidget {
  const CheckoutOfferPicker({
    required this.offers, required this.selected, required this.delivery,
    required this.onSelected, required this.onRefresh,
    required this.subTotal, super.key,
  });

  final Future<List<StoreOffer>>? offers;
  final StoreOffer? selected;
  final bool delivery;
  final num? subTotal;
  final ValueChanged<StoreOffer?>? onSelected;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    if (offers == null) return Text(l.offers.storeRequired);
    return FutureBuilder<List<StoreOffer>>(
      future: offers,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const LinearProgressIndicator();
        }
        if (snapshot.hasError) {
          return TextButton.icon(onPressed: onRefresh, icon: const Icon(Icons.refresh),
              label: Text(l.offers.loadFailed));
        }
        final now = DateTime.now();
        final eligible = snapshot.data?.where((offer) => offer.isAvailableAt(now) &&
            (delivery || offer.discountPercentage > 0)).toList() ?? const <StoreOffer>[];
        if (eligible.isEmpty && selected == null) return Text(l.offers.noEligible);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.offers.choose, style: Theme.of(context).textTheme.titleMedium),
            for (final offer in eligible)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: StoreOfferTicket(
                  key: ValueKey(offer.id),
                  offer: offer,
                  includeDelivery: delivery,
                  selected: selected?.id == offer.id,
                  actionLabel: selected?.id == offer.id ? l.offers.applied : l.offers.apply,
                  savingLabel: subTotal != null && offer.discountPercentage > 0
                      ? l.offers.saving(l.cart.amount(offer.estimatedDiscount(subTotal!)))
                      : null,
                  onTap: onSelected == null ? null : () => onSelected!(offer),
                ),
              ),
            if (selected != null)
              TextButton(
                onPressed: onSelected == null ? null : () => onSelected!(null),
                child: Text(l.offers.remove),
              ),
            TextButton(onPressed: onRefresh, child: Text(l.cart.retry)),
          ],
        );
      },
    );
  }
}
