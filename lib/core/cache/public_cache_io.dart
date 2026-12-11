import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import 'cache_entry.dart';

/// Versioned, disposable application cache. Only public responses belong here.
class PublicDiskCache {
  PublicDiskCache(this.namespace, {required this.maxBytes, this.directory});

  final String namespace;
  final int maxBytes;
  final Directory? directory;
  Future<void> _writes = Future.value();

  Future<Directory> _root() async {
    if (directory case final root?) return root;
    final base = await getApplicationCacheDirectory();
    return Directory('${base.path}/luqma_public_v1/$namespace');
  }

  File _file(Directory root, String key) =>
      File('${root.path}/${sha256.convert(utf8.encode(key))}.cache');

  Future<CacheEntry?> read(String key) async {
    try {
      final file = _file(await _root(), key);
      if (!await file.exists()) return null;
      final length = await file.length();
      if (length > 6 * 1024 * 1024 || length > maxBytes || length == 0)
        throw const FormatException();
      final bytes = await file.readAsBytes();
      final separator = bytes.indexOf(10);
      if (separator <= 0 || separator > 8192 || separator == bytes.length - 1) {
        throw const FormatException();
      }
      final header =
          jsonDecode(utf8.decode(bytes.sublist(0, separator))) as Map;
      final savedAt = DateTime.parse(header['savedAt'] as String).toUtc();
      return CacheEntry(Uint8List.sublistView(bytes, separator + 1), savedAt,
          etag: header['etag'] as String?,
          lastModified: header['lastModified'] as String?);
    } catch (_) {
      // A successful replacement is atomic. A damaged entry is a miss.
      return null;
    }
  }

  Future<void> write(String key, CacheEntry entry) => _enqueue(() async {
        final header = utf8.encode('${jsonEncode({
              'savedAt': entry.savedAt.toUtc().toIso8601String(),
              'etag': entry.etag,
              'lastModified': entry.lastModified,
            })}\n');
        if (header.length > 8192 ||
            entry.bytes.isEmpty ||
            header.length + entry.bytes.length > maxBytes) return;
        final root = await _root();
        await root.create(recursive: true);
        final file = _file(root, key);
        final temp = File('${file.path}.tmp');
        try {
          final payload = BytesBuilder(copy: false)
            ..add(header)
            ..add(entry.bytes);
          await temp.writeAsBytes(payload.takeBytes(), flush: true);
          await temp.rename(file.path);
          await _evict(root);
        } finally {
          if (await temp.exists()) await temp.delete();
        }
      });

  Future<void> remove(String key) => _enqueue(() async {
        final file = _file(await _root(), key);
        if (await file.exists()) await file.delete();
      });

  Future<void> _enqueue(Future<void> Function() action) {
    _writes = _writes.then((_) => action()).catchError((Object _) {});
    return _writes;
  }

  Future<void> _evict(Directory root) async {
    final entries = <(File, FileStat)>[];
    var bytes = 0;
    await for (final path in root.list(followLinks: false)) {
      if (path is! File) continue;
      if (path.path.endsWith('.tmp')) {
        await path.delete();
      } else if (path.path.endsWith('.cache')) {
        final stat = await path.stat();
        entries.add((path, stat));
        bytes += stat.size;
      }
    }
    entries.sort((a, b) => a.$2.modified.compareTo(b.$2.modified));
    var count = entries.length;
    for (final (file, stat) in entries) {
      if (bytes <= maxBytes && count <= 256) break;
      await file.delete();
      bytes -= stat.size;
      count--;
    }
  }
}
