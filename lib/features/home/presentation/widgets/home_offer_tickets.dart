import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../offers/domain/store_offer.dart';
import '../../../offers/domain/store_offers_repository.dart';
import '../../../offers/presentation/store_offer_ticket.dart';

class HomeOfferTickets extends StatefulWidget {
  const HomeOfferTickets({
    required this.getOffers,
    this.preparedOffers,
    required this.onOfferTap,
    super.key,
  });

  final GetStoreOffersUseCase getOffers;
  final ({List<StoreOffer>? value, Future<List<StoreOffer>>? request})
      Function()? preparedOffers;
  final ValueChanged<StoreOffer> onOfferTap;

  @override
  State<HomeOfferTickets> createState() => _HomeOfferTicketsState();
}

class _HomeOfferTicketsState extends State<HomeOfferTickets>
    with WidgetsBindingObserver {
  List<StoreOffer> _offers = const [];
  Timer? _expiry;
  int _request = 0;
  bool _failed = false;
  bool _wasBackgrounded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final prepared = widget.preparedOffers?.call();
    if (prepared?.value case final value?) {
      _offers =
          value.where((offer) => offer.isAvailableAt(DateTime.now())).toList();
      _scheduleExpiry();
    } else {
      unawaited(_reload(prepared?.request));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _wasBackgrounded = true;
    } else if (state == AppLifecycleState.resumed && _wasBackgrounded) {
      _wasBackgrounded = false;
      _removeExpired();
      unawaited(_reload());
    }
  }

  Future<void> _reload([Future<List<StoreOffer>>? pending]) async {
    final request = ++_request;
    try {
      final offers = await (pending ?? widget.getOffers());
      if (!mounted || request != _request) return;
      final now = DateTime.now();
      setState(() {
        _failed = false;
        _offers = offers.where((offer) => offer.isAvailableAt(now)).toList();
      });
      _scheduleExpiry();
    } catch (_) {
      if (mounted && request == _request) setState(() => _failed = true);
    }
  }

  void _removeExpired() {
    final now = DateTime.now();
    setState(() {
      _offers = _offers.where((offer) => offer.isAvailableAt(now)).toList();
    });
    _scheduleExpiry();
  }

  void _scheduleExpiry() {
    _expiry?.cancel();
    if (_offers.isEmpty) return;
    final deadline = _offers
        .map((offer) => offer.endsAt)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    _expiry = Timer(deadline.difference(DateTime.now()), _removeExpired);
  }

  @override
  void dispose() {
    _expiry?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final now = DateTime.now();
    final offers = _offers.where((offer) => offer.isAvailableAt(now)).toList();
    if (offers.isEmpty) {
      if (!_failed) return const SizedBox.shrink();
      return TextButton.icon(
        onPressed: _reload,
        icon: const Icon(Icons.refresh),
        label: Text(l.offers.loadFailed),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.offers.title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: AppSpacing.sm),
        for (final offer in offers)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: StoreOfferTicket(
              key: ValueKey(offer.id),
              offer: offer,
              onTap: () => widget.onOfferTap(offer),
            ),
          ),
      ],
    );
  }
}
