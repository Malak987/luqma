/// Shares one in-flight future for the same key.
///
/// The result is not kept after it completes, so the next call reads the
/// server again. Use it for public reads only. Do not share checkout, cart,
/// or any other customer-scoped write.
/// One gate for public catalog reads. Customer writes must not use it.
final InFlightRequestGate publicCatalogReads = InFlightRequestGate();

String catalogReadKey(String path, Map<String, Object> query) {
  final names = query.keys.toList()..sort();
  return Uri(path: path, queryParameters: {
    for (final name in names) name: query[name].toString(),
  }).toString();
}

class InFlightRequestGate {
  InFlightRequestGate({this.timeout = const Duration(seconds: 25)});

  final Duration timeout;
  final Map<String, Future<Object?>> _inflight = <String, Future<Object?>>{};

  Future<T> share<T>(String key, Future<T> Function() action) {
    final existing = _inflight[key];
    if (existing != null) {
      return existing.then((value) => value as T);
    }
    final future = Future<T>.sync(action).timeout(timeout);
    _inflight[key] = future;
    return future.whenComplete(() {
      if (identical(_inflight[key], future)) _inflight.remove(key);
    });
  }
}
