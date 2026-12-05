import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../address/domain/entities/address.dart';
import '../../../catalog/data/datasources/google_store_route_distance.dart';
import '../../../catalog/domain/queries/store_query.dart';
import '../../../catalog/domain/usecases/get_store_details_use_case.dart';
import '../../../orders/domain/order_repository.dart';
import '../../domain/entities/cart.dart';
import '../../domain/entities/delivery_quote.dart';
import 'cart_checkout_panel.dart';

class CheckoutDeliveryQuote extends StatefulWidget {
  const CheckoutDeliveryQuote({
    required this.storeId, required this.address, required this.cart,
    required this.stale, required this.delivery, super.key,
  });

  final String? storeId;
  final Address? address;
  final Cart cart;
  final bool stale, delivery;

  @override
  State<CheckoutDeliveryQuote> createState() => _CheckoutDeliveryQuoteState();
}

class _CheckoutDeliveryQuoteState extends State<CheckoutDeliveryQuote> {
  late final Future<DeliveryQuote?> _quote = _load();

  Future<DeliveryQuote?> _load() async {
    final id = widget.storeId;
    final address = widget.address;
    if (!widget.delivery || id == null || address == null ||
        !sl.isRegistered<GoogleStoreRouteDistance>()) return null;
    final destination = (latitude: address.latitude, longitude: address.longitude);
    if (!isValidStoreOrigin(destination)) return null;
    await sl<GetStoreTablesUseCase>().verifyCartStore(id, widget.cart);
    if (!mounted) return null;
    final store = (await sl<GetStoreDetailsUseCase>()(id)).store;
    if (!mounted || !store.hasUsableCoordinates) return null;
    final trip = await sl<GoogleStoreRouteDistance>().roadTrip(
      (latitude: store.latitude!, longitude: store.longitude!), destination,
    );
    if (trip == null) return null;
    return DeliveryQuote(distanceMeters: trip.distanceMeters, duration: trip.duration,
      baseFee: store.deliveryFee);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return FutureBuilder<DeliveryQuote?>(
      future: _quote,
      builder: (context, snapshot) {
        final quote = snapshot.data;
        final ar = l.orders.ar;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (quote != null) ...[
            Text(ar ? 'مدة الطريق: ${l.catalog.deliveryMinutes((quote.duration.inSeconds / 60).ceil())}'
                : 'Drive time: ${l.catalog.deliveryMinutes((quote.duration.inSeconds / 60).ceil())}'),
            Text(l.catalog.distanceKm(quote.distanceMeters / 1000)),
            const SizedBox(height: 8),
          ],
          CartPriceBreakdown(subTotal: widget.cart.subTotal, stale: widget.stale,
            deliveryRequested: widget.delivery, estimatedFee: quote?.estimatedFee),
          if (quote?.estimatedFee != null) Text(
            ar ? 'تقدير: رسم المطعم لأول ٣ كم، ثم ١٠ ج.م لكل كم إضافي بدأ. الرسوم النهائية من السيرفر.'
                : 'Estimate: the store’s fee covers 3 km, then EGP 10 per started kilometre. Final fees are confirmed by the server.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ]);
      },
    );
  }
}
