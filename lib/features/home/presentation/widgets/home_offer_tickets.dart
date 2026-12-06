import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../offers/domain/store_offer.dart';
import '../../../offers/domain/store_offers_repository.dart';
import '../../../offers/presentation/store_offer_ticket.dart';

class HomeOfferTickets extends StatefulWidget {
  const HomeOfferTickets({
    required this.getOffers,
    required this.onOfferTap,
    super.key,
  });

  final GetStoreOffersUseCase getOffers;
  final ValueChanged<StoreOffer> onOfferTap;

  @override
  State<HomeOfferTickets> createState() => _HomeOfferTicketsState();
}

class _HomeOfferTicketsState extends State<HomeOfferTickets> {
  late Future<List<StoreOffer>> _offers = widget.getOffers();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return FutureBuilder<List<StoreOffer>>(
      future: _offers,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return TextButton.icon(
            onPressed: () => setState(() => _offers = widget.getOffers()),
            icon: const Icon(Icons.refresh),
            label: Text(l.offers.loadFailed),
          );
        }
        final now = DateTime.now();
        final offers = snapshot.data?.where((offer) => offer.isAvailableAt(now)).toList();
        if (offers == null || offers.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.offers.title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: AppSpacing.sm),
            for (final offer in offers)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: StoreOfferTicket(
                  key: ValueKey(offer.id), offer: offer,
                  onTap: () => widget.onOfferTap(offer),
                ),
              ),
          ],
        );
      },
    );
  }
}
