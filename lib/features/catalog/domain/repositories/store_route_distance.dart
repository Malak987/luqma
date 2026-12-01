import '../queries/store_query.dart';

/// Road distance in meters from each store to the chosen delivery address.
/// An absent result represents a route the provider could not confirm.
abstract interface class StoreRouteDistance {
  Future<Map<StoreOrigin, int>> measure(
    List<StoreOrigin> stores,
    StoreOrigin deliveryAddress,
  );
}
