import '../../../../core/error/failures.dart';
import '../queries/store_query.dart';

/// Road distance in meters from each store to the chosen delivery address.
/// An absent result represents a route the provider could not confirm.
abstract interface class StoreRouteDistance {
  Future<Map<StoreOrigin, int>> measure(
    List<StoreOrigin> stores,
    StoreOrigin deliveryAddress,
  );
}

abstract interface class StoreRouteTiming implements StoreRouteDistance {
  Future<({int distanceMeters, Duration duration})?> roadTrip(
    StoreOrigin store, StoreOrigin deliveryAddress,
  );
}

/// The store loaded, but its road distance could not be verified.
class StoreRouteFailure extends Failure {
  const StoreRouteFailure({super.debugMessage}) : super(FailureCode.network);
}
