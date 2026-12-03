import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/queries/catalog_paging.dart';
import '../../domain/usecases/has_store_offers_use_case.dart';

/// Remembers, per store id, whether the store has an active offer. A card
/// asks for its own store once; the answer is cached for the screen's life, so
/// scrolling back never repeats the request. A failed check shows no badge.
class StoreOffersCubit extends Cubit<Map<String, bool>> {
  StoreOffersCubit({
    required HasStoreOffersUseCase hasOffers,
    required CatalogPaging paging,
  })  : _hasOffers = hasOffers,
        _paging = paging,
        super(const <String, bool>{});

  final HasStoreOffersUseCase _hasOffers;
  final CatalogPaging _paging;
  final Set<String> _requested = <String>{};

  Future<void> ensure(String storeId) async {
    final id = storeId.toLowerCase();
    if (isClosed || !_requested.add(id)) return;
    try {
      final result = await _hasOffers(storeId, firstPage: _paging.firstPage);
      if (isClosed) return;
      emit(<String, bool>{...state, id: result});
    } catch (_) {
      // No badge when the check fails; the store list stays usable.
    }
  }
}
