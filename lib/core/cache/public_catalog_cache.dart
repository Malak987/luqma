import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../network/inflight_request_gate.dart';
import 'public_cache.dart';

/// Public browsing cache. Never pass account responses or checkout quotes.
class PublicCatalogCache {
  PublicCatalogCache({PublicDiskCache? disk, InFlightRequestGate? requests})
      : _disk = disk ?? PublicDiskCache('catalog', maxBytes: 16 * 1024 * 1024),
        _requests = requests ?? InFlightRequestGate();

  final PublicDiskCache _disk;
  final InFlightRequestGate _requests;

  Future<T> read<T>({
    required String key,
    required Duration freshness,
    required T Function(Object?) parse,
    required Future<Response<Object?>> Function(CacheEntry?) fetch,
    bool force = false,
    bool refreshInBackground = false,
    bool Function(Object?, T)? cacheable,
  }) async {
    CacheEntry? cached = await _disk.read(key);
    T? value;
    if (cached != null) {
      try {
        value = parse(jsonDecode(utf8.decode(cached.bytes)));
      } catch (_) {
        await _disk.remove(key);
        cached = null;
      }
    }
    final previous = cached;
    final cachedValue = value;
    final withinStaleLimit = previous?.isFresh(const Duration(days: 7)) == true;
    if (!force && cachedValue != null && previous?.isFresh(freshness) == true) {
      return cachedValue;
    }
    final refresh = _requests.share<T>(force ? 'live:$key' : key, () async {
      try {
        final response =
            await fetch(previous).timeout(const Duration(seconds: 20));
        final now = DateTime.now().toUtc();
        if (response.statusCode == 304 &&
            previous != null &&
            cachedValue != null) {
          await _disk.write(
              key,
              CacheEntry(previous.bytes, now,
                  etag: previous.etag, lastModified: previous.lastModified));
          return cachedValue;
        }
        final parsed = parse(response.data);
        if (response.headers.value('cache-control')?.contains('no-store') ==
            true) {
          await _disk.remove(key);
          return parsed;
        }
        if (cacheable?.call(response.data, parsed) == false) return parsed;
        final bytes =
            Uint8List.fromList(utf8.encode(jsonEncode(response.data)));
        if (bytes.length <= 1024 * 1024) {
          await _disk.write(
              key,
              CacheEntry(bytes, now,
                  etag: response.headers.value('etag'),
                  lastModified: response.headers.value('last-modified')));
        }
        return parsed;
      } catch (_) {
        if (!force && withinStaleLimit && cachedValue != null) {
          return cachedValue;
        }
        rethrow;
      }
    });
    if (!force &&
        refreshInBackground &&
        withinStaleLimit &&
        cachedValue != null) {
      unawaited(
          refresh.then<void>((_) {}, onError: (Object _, StackTrace __) {}));
      return cachedValue;
    }
    return refresh;
  }

  /// Lenient display parsers skip bad records. Keep the prior snapshot if a
  /// response contained records that could not be parsed.
  static bool completeCollection(Object? body, int parsedLength) {
    final data = body is Map ? body['data'] : null;
    final rows = data is Map ? data['items'] : data;
    return rows is List && rows.length == parsedLength;
  }

  static Options validators(CacheEntry? cached) => Options(
        headers: {
          if (cached?.etag case final tag?) 'If-None-Match': tag,
          if (cached?.lastModified case final value?)
            'If-Modified-Since': value,
        },
        validateStatus: (status) =>
            status == 304 || (status != null && status >= 200 && status < 300),
      );
}
