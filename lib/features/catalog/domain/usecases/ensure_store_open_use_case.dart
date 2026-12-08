import '../../../../core/error/failures.dart';
import '../entities/store.dart';
import '../repositories/store_details_repository.dart';
import 'get_store_details_use_case.dart';

/// Use the server's current status. The published hours are display-only:
/// they do not include a time zone, weekday schedule, or closure exceptions.
class EnsureStoreOpenUseCase {
  const EnsureStoreOpenUseCase(this._getStore);

  final GetStoreDetailsUseCase _getStore;

  static const closedCode = 'store_closed';
  static const unknownCode = 'store_availability_unknown';

  static const unavailable = FailureException(
    Failure(FailureCode.validation, backendCode: unknownCode),
  );

  Future<Store> call(String? storeId) async {
    if (storeId == null || storeId.isEmpty) throw unavailable;
    final StoreDetailsSnapshot snapshot;
    try {
      snapshot = await _getStore(storeId, force: true);
    } catch (_) {
      throw unavailable;
    }
    final store = snapshot.store;
    if (store.id.toLowerCase() != storeId.toLowerCase()) throw unavailable;
    if (!store.isActive || store.isOpenNow == false) {
      throw const FailureException(
        Failure(FailureCode.validation, backendCode: closedCode),
      );
    }
    if (store.isOpenNow != true) throw unavailable;
    return store;
  }
}
