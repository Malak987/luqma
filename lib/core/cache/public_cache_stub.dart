import 'cache_entry.dart';

class PublicDiskCache {
  const PublicDiskCache(this.namespace,
      {required this.maxBytes, Object? directory});
  final String namespace;
  final int maxBytes;
  Future<CacheEntry?> read(String key) async => null;
  Future<void> write(String key, CacheEntry entry) async {}
  Future<void> remove(String key) async {}
}
