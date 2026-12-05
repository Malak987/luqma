import '../../../../core/error/failures.dart';
import '../repositories/address_repository.dart';

class DeleteAddressUseCase {
  const DeleteAddressUseCase(this._repository);
  final AddressDeletionRepository _repository;

  Future<void> call(String id) async {
    final value = id.trim();
    if (value.isEmpty) throw const FailureException(Failure(FailureCode.validation));
    await _repository.deleteAddress(value);
  }
}
