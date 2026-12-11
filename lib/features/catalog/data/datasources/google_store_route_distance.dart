import 'package:dio/dio.dart';

import '../../../../core/error/failures.dart';
import '../../domain/queries/store_query.dart';
import '../../domain/repositories/store_route_distance.dart';

typedef StoreRoadTrip = ({int distanceMeters, Duration duration});

/// Calls Luqma's HTTPS adapter for Google Routes. The Google key stays server-side.
class GoogleStoreRouteDistance implements StoreRouteTiming {
  GoogleStoreRouteDistance(this._dio, {required this.endpoint, required this.getToken});

  final Dio _dio;
  final String endpoint;
  final Future<String?> Function() getToken;

  static const int _batchSize = 25;

  @override
  Future<Map<StoreOrigin, int>> measure(
    List<StoreOrigin> stores,
    StoreOrigin deliveryAddress,
  ) async {
    if (stores.isEmpty) return const {};
    final distances = <StoreOrigin, int>{};
    try {
      for (var offset = 0; offset < stores.length; offset += _batchSize) {
        final batch = stores.skip(offset).take(_batchSize).toList(growable: false);
        final data = await _routes(batch, deliveryAddress);
        final meters = data is Map ? data['distanceMeters'] : null;
        if (meters is! List || meters.length != batch.length) {
          throw const FormatException('Invalid delivery route response');
        }
        for (var index = 0; index < batch.length; index++) {
          final value = meters[index];
          if (value == null) continue;
          if (value is! int || value < 0) {
            throw const FormatException('Invalid route distance');
          }
          distances[batch[index]] = value;
        }
      }
    } on DioException {
      throw const FailureException(StoreRouteFailure());
    } on FormatException {
      throw const FailureException(StoreRouteFailure(debugMessage: 'Invalid delivery route response'));
    }
    return distances;
  }

  Future<StoreRoadTrip?> roadTrip(StoreOrigin store, StoreOrigin address) async {
    final data = await _routes([store], address);
    if (data is! Map) return null;
    final distances = data['distanceMeters'];
    final durations = data['durationSeconds'];
    if (distances is! List || distances.length != 1 ||
        durations is! List || durations.length != 1) return null;
    final meters = distances.single;
    final seconds = durations.single;
    if (meters is! int || meters < 0 || seconds is! int || seconds < 0) return null;
    return (distanceMeters: meters, duration: Duration(seconds: seconds));
  }

  Future<Object?> _routes(List<StoreOrigin> batch, StoreOrigin deliveryAddress) async {
    final uri = Uri.tryParse(endpoint);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty ||
        uri.userInfo.isNotEmpty || uri.hasFragment || uri.hasQuery) {
      throw const FailureException(StoreRouteFailure(
        debugMessage: 'Delivery routes service is not configured',
      ));
    }
    final token = await getToken();
    if (token == null || token.isEmpty) {
      throw const FailureException(Failure(FailureCode.invalidCredentials));
    }

    final response = await _dio.postUri<Object?>(
      uri,
      data: {
        'deliveryAddress': _coordinates(deliveryAddress),
        'stores': batch.map(_coordinates).toList(growable: false),
      },
      options: Options(
        // Set before Dio opens the socket. A 3xx must not carry the bearer.
        followRedirects: false,
        maxRedirects: 0,
        headers: {'Authorization': 'Bearer $token'},
      ),
    );
    return response.data;
  }

  Map<String, double> _coordinates(StoreOrigin origin) => {
    'latitude': origin.latitude,
    'longitude': origin.longitude,
  };
}
