import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../catalog/domain/usecases/get_stores_use_case.dart';
import '../../domain/entities/cart.dart';
import '../../../offers/domain/store_offer.dart';
import '../../domain/entities/delivery_quote.dart';
import 'cart_checkout_panel.dart';

class CheckoutDeliveryQuote extends StatelessWidget {
  const CheckoutDeliveryQuote({
    required this.quote, required this.cart, required this.stale,
    required this.delivery, this.dineIn = false, this.offer, super.key,
  });

  final Future<DeliveryQuote?>? quote;
  final Cart cart;
  final bool stale, delivery, dineIn;
  final StoreOffer? offer;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return FutureBuilder<DeliveryQuote?>(
      future: quote,
      builder: (context, snapshot) {
        final result = snapshot.data;
        final outOfRange = result != null &&
            result.distanceMeters > GetStoresUseCase.maximumDeliveryMeters;
        final ar = l.orders.ar;
        final roadFee = outOfRange ? null : result?.estimatedFee;
        final selected = offer;
        final discount = selected?.estimatedDiscount(cart.subTotal);
        final fee = roadFee != null && selected?.isFreeDelivery == true ? 0 : roadFee;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (snapshot.connectionState == ConnectionState.waiting)
            const LinearProgressIndicator()
          else if (outOfRange)
            Text(l.catalog.storesOutsideDeliveryArea)
          else if (delivery && quote != null && fee == null)
            Text(ar ? 'تعذر التحقق من التوصيل لهذا العنوان' : 'Delivery could not be verified for this address'),
          if (!outOfRange)
            if (result?.duration case final duration?)
              Text(ar ? 'مدة الطريق: ${l.catalog.deliveryMinutes((duration.inSeconds / 60).ceil())}'
                : 'Drive time: ${l.catalog.deliveryMinutes((duration.inSeconds / 60).ceil())}'),
          if (result != null && !outOfRange)
            Text(l.catalog.distanceKm(result.distanceMeters / 1000)),
          CartPriceBreakdown(subTotal: cart.subTotal, stale: stale,
            deliveryRequested: delivery, estimatedFee: fee,
            dineIn: dineIn, estimatedDiscount: discount),
          if (dineIn || selected != null) Text(l.offers.finalAtConfirmation),
        ]);
      },
    );
  }
}
