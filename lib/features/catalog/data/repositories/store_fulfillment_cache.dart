import '../../domain/entities/store.dart';

class StoreFulfillmentCache {
  final _byId = <String, StoreFulfillment>{};

  Store resolve(Store store) {
    final id = store.id.toLowerCase();
    final previous = _byId.remove(id);
    final resolved =
        previous == null ? store : store.withKnownFulfillment(previous);
    final flags = resolved.fulfillment;
    if (flags.pickup != null ||
        flags.dineIn != null ||
        flags.delivery != null) {
      _byId[id] = flags;
      if (_byId.length > 200) _byId.remove(_byId.keys.first);
    }
    return resolved;
  }
}
