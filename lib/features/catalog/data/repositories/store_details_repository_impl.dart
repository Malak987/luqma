import 'package:dio/dio.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/cache/public_catalog_cache.dart';
import '../../../../core/network/inflight_request_gate.dart';
import '../../../../core/network/dio_client.dart';
import '../../domain/entities/store.dart';
import '../../domain/queries/catalog_identifiers.dart';
import '../../domain/repositories/store_details_repository.dart';
import '../models/catalog_response_envelope_model.dart';
import '../models/store_model.dart';
import 'store_fulfillment_cache.dart';

/// In-memory, bounded, per-store and per-origin snapshots. In-flight requests
/// for the same key are shared; errors never overwrite a confirmed snapshot.
class StoreDetailsRepositoryImpl implements StoreDetailsRepository {
  StoreDetailsRepositoryImpl(this._client,
      {this.ttl = const Duration(minutes: 3), DateTime Function()? clock,
      StoreFulfillmentCache? fulfillment, PublicCatalogCache? disk})
      : _clock = clock ?? DateTime.now, _fulfillment = fulfillment, _disk = disk;
  final DioClient _client;
  final StoreFulfillmentCache? _fulfillment;
  final PublicCatalogCache? _disk;
  int _requestSequence = 0;
  final _latest = <String, int>{};
  final Duration ttl;
  final DateTime Function() _clock;
  final Map<String, StoreDetailsSnapshot> _cache = {};
  final Map<String, Future<StoreDetailsSnapshot>> _inFlight = {};

  String _key(String id, StoreDetailsLocation? location) =>
      '${id.toLowerCase()}|${location?.latitude}|${location?.longitude}';

  @override
  StoreDetailsSnapshot? cached(String id, StoreDetailsLocation? location) =>
      _cache[_key(id, location)];

  @override
  Future<StoreDetailsSnapshot> get(String id,
      {StoreDetailsLocation? location, bool force = false}) {
    if (!isCatalogId(id) || (location != null && !location.isValid)) {
      return Future.error(
          const FailureException(Failure(FailureCode.validation)));
    }
    final key = _key(id, location);
    final previous = _cache[key];
    final age =
        previous == null ? null : _clock().difference(previous.fetchedAt);
    if (!force &&
        previous != null &&
        age != null &&
        !age.isNegative &&
        age < ttl) {
      return Future.value(previous);
    }
    final requestKey = force ? "live:$key" : key;
    final running = _inFlight[requestKey];
    if (running != null) return running;
    final generation = ++_requestSequence;
    _latest[key] = generation;
    final future = _fetch(id, location, force: force).then((snapshot) {
      if (_latest[key] != generation) return snapshot;
      _cache.remove(key);
      _cache[key] = snapshot;
      if (_cache.length > 50) _cache.remove(_cache.keys.first);
      return snapshot;
    });
    _inFlight[requestKey] = future;
    void clear() {
      _inFlight.remove(requestKey);
      if (_latest[key] == generation) _latest.remove(key);
    }
    future.then<void>((_) => clear(), onError: (Object _, StackTrace __) => clear());
    return future;
  }

  Future<StoreDetailsSnapshot> _fetch(
      String id, StoreDetailsLocation? location, {required bool force}) async {
    try {
      final path = '/api/Store/GetById/$id';
      final query = <String, Object>{
        if (location != null) ...{
          'latitude': location.latitude,
          'longitude': location.longitude,
        },
      };
      Store parse(Object? data) {
        final store = StoreModel.fromJson(
            CatalogResponseEnvelopeModel.fromJson(data).requireSuccess()).toDomain();
        if (store.id.toLowerCase() != id.toLowerCase()) {
          throw const FailureException(Failure(FailureCode.unknown));
        }
        return store;
      }
      final disk = _disk;
      final store = disk == null || force
          ? parse((await _client.dio.get<Object?>(
              path, queryParameters: query.isEmpty ? null : query)).data)
          : await disk.read(
              key: catalogReadKey(path, query),
              freshness: ttl,
              parse: parse,
              fetch: (cached) => _client.dio.get<Object?>(path,
                  queryParameters: query.isEmpty ? null : query,
                  options: PublicCatalogCache.validators(cached)),
            );
      return StoreDetailsSnapshot(_fulfillment?.resolve(store) ?? store, _clock());
    } on FailureException {
      rethrow;
    } on RemoteException catch (e) {
      throw FailureException(Failure(e.code));
    } on DioException catch (e) {
      final isNetwork = e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.sendTimeout ||
          e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.badCertificate;
      throw FailureException(
          Failure(isNetwork ? FailureCode.network : FailureCode.unknown));
    } catch (_) {
      throw const FailureException(Failure(FailureCode.unknown));
    }
  }
}
