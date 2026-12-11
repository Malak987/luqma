import 'dart:typed_data';

class CacheEntry {
  const CacheEntry(this.bytes, this.savedAt,
      {this.etag, this.lastModified, this.persist = true});

  final Uint8List bytes;
  final DateTime savedAt;
  final String? etag, lastModified;
  final bool persist;

  bool isFresh(Duration freshness, {DateTime? now}) {
    final age = (now ?? DateTime.now()).difference(savedAt);
    return !age.isNegative && age < freshness;
  }
}
