import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/features/catalog/data/datasources/google_store_route_distance.dart';

void main() {
  test('travel estimate uses both values for the same store-to-address route', () async {
    const store = (latitude: 26.55, longitude: 31.69);
    const address = (latitude: 26.56, longitude: 31.70);
    final dio = Dio();
    addTearDown(() => dio.close(force: true));
    final payloads = <Object?>[];
    var response = <String, Object?>{
      'distanceMeters': [3800],
      'durationSeconds': [542],
    };
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      payloads.add(options.data);
      expect(options.followRedirects, isFalse);
      expect(options.maxRedirects, 0);
      handler.resolve(Response<Object?>(requestOptions: options, data: response));
    }));
    final routes = GoogleStoreRouteDistance(dio,
      endpoint: 'https://routes.example.com/store-route-distances',
      getToken: () async => 'fake-token',
    );

    final result = await routes.roadTrip(store, address);
    expect(result, (distanceMeters: 3800, duration: const Duration(seconds: 542)));
    expect(payloads.single, {
      'stores': [{'latitude': 26.55, 'longitude': 31.69}],
      'deliveryAddress': {'latitude': 26.56, 'longitude': 31.70},
    });

    response = {'distanceMeters': [3800]};
    expect(await routes.roadTrip(store, address), isNull);
  });
}
