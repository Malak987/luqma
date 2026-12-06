import '../../../core/error/failures.dart';
import '../../catalog/domain/queries/catalog_identifiers.dart';
import 'store_offer.dart';

abstract interface class StoreOffersRepository {
  Future<List<StoreOffer>> list({String? storeId});
  Future<StoreOffer> getById(String id);
}

class GetStoreOffersUseCase {
  const GetStoreOffersUseCase(this._repository);
  final StoreOffersRepository _repository;

  Future<List<StoreOffer>> call({String? storeId}) async {
    if (storeId != null && !isCatalogId(storeId)) return const [];
    final offers = await _repository.list(storeId: storeId);
    final now = DateTime.now();
    return offers.where((offer) => offer.isAvailableAt(now) &&
        (storeId == null || offer.belongsTo(storeId))).toList(growable: false);
  }
}

class GetStoreOfferUseCase {
  const GetStoreOfferUseCase(this._repository);
  final StoreOffersRepository _repository;

  Future<StoreOffer> call(String id, {required String storeId}) async {
    const unavailable = FailureException(
      Failure(FailureCode.validation, backendCode: 'offer_unavailable'),
    );
    if (!isCatalogId(id) || !isCatalogId(storeId)) throw unavailable;
    final offer = await _repository.getById(id);
    if (offer.id.toLowerCase() != id.toLowerCase() ||
        !offer.belongsTo(storeId) || !offer.isAvailableAt(DateTime.now())) {
      throw unavailable;
    }
    return offer;
  }
}
