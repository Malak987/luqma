import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../catalog/domain/usecases/get_stores_use_case.dart';
import '../../domain/entities/cart.dart';
import '../../domain/entities/delivery_quote.dart';
import 'cart_checkout_panel.dart';

class CheckoutDeliveryQuote extends StatelessWidget {
  const CheckoutDeliveryQuote({
    required this.quote, required this.cart, required this.stale,
    required this.delivery, super.key,
  });

  final Future<DeliveryQuote?>? quote;
  final Cart cart;
  final bool stale, delivery;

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
        final fee = outOfRange ? null : result?.estimatedFee;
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
            deliveryRequested: delivery, estimatedFee: fee),
          if (fee != null && fee != result?.baseFee)
            Text(ar ? 'يشمل ١٠ ج.م لكل كيلومتر إضافي بدأ بعد ٣ كم'
                : 'Includes EGP 10 per started kilometre beyond 3 km'),
        ]);
      },
    );
  }
}
