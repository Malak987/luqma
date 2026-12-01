import '../../../address/domain/entities/address.dart';
import '../../domain/queries/store_query.dart';

extension DeliveryStoreOrigin on Address? {
  StoreOrigin? get storeOrigin {
    final address = this;
    return address == null
        ? null
        : (latitude: address.latitude, longitude: address.longitude);
  }
}
