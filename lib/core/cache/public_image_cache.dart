import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../network/api_constants.dart';
import 'public_cache.dart';
import 'public_image_transport_stub.dart'
    if (dart.library.io) 'public_image_transport_io.dart';

Uri? publicImageUri(String? value, {bool allowRelative = false}) {
  final text = value?.trim() ?? '';
  if (text.isEmpty || RegExp(r'[\s\\]').hasMatch(text)) return null;
  var uri = Uri.tryParse(text);
  if (uri == null) return null;
  if (!uri.hasScheme && allowRelative && !uri.hasAuthority) {
    uri = Uri.parse(ApiConstants.baseUrl).resolveUri(uri);
  }
  if (uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      (uri.hasPort && uri.port != 443)) return null;
  return uri.removeFragment();
}

final publicImages = PublicImageCache();

class PublicImageCache {
  PublicImageCache({
    PublicDiskCache? disk,
    Future<CacheEntry?> Function(Uri, CacheEntry?)? download,
  })  : _disk = disk ?? PublicDiskCache('images', maxBytes: 64 * 1024 * 1024),
        _download = download ?? fetchPublicImage;

  final PublicDiskCache _disk;
  final Future<CacheEntry?> Function(Uri, CacheEntry?) _download;
  final _pending = <String, Future<CacheEntry?>>{};
  final _waiting = <Completer<void>>[];
  int _downloads = 0;
  final _prepared = <Uri, (CacheEntry, DateTime)>{};
  int _preparedBytes = 0;
  static const _startupByteLimit = 8 * 1024 * 1024;

  CacheEntry? _preparedEntry(Uri uri) {
    final item = _prepared[uri];
    if (item == null) return null;
    if (DateTime.now().isBefore(item.$2)) return item.$1;
    _forgetPrepared(uri);
    return null;
  }

  Uint8List? preparedBytes(Uri uri) => _preparedEntry(uri)?.bytes;

  /// Keeps a short-lived, bounded handoff to the first widgets. Reuse the
  /// same byte object so Flutter can reuse the decoded image provider key.
  Future<Uint8List?> prepare(Uri uri) async {
    final entry = _preparedEntry(uri) ??
        await _disk.read(uri.toString()) ??
        await _sharedRefresh(uri, null);
    if (entry == null) return null;
    if (entry.persist && entry.bytes.length <= _startupByteLimit) {
      _forgetPrepared(uri);
      while (_prepared.isNotEmpty &&
          (_prepared.length >= 10 ||
              _preparedBytes + entry.bytes.length > _startupByteLimit)) {
        _forgetPrepared(_prepared.keys.first);
      }
      _prepared[uri] = (entry, DateTime.now().add(const Duration(seconds: 20)));
      _preparedBytes += entry.bytes.length;
    }
    return entry.bytes;
  }

  void _forgetPrepared(Uri uri) {
    _preparedBytes -= _prepared.remove(uri)?.$1.bytes.length ?? 0;
  }

  Future<CacheEntry?> _sharedRefresh(Uri uri, CacheEntry? old) {
    final key = uri.toString();
    return _pending[key] ??= _refresh(uri, old).whenComplete(() {
      _pending.remove(key);
    });
  }

  Stream<Uint8List> watch(Uri uri, Duration freshness) async* {
    final old = _preparedEntry(uri) ?? await _disk.read(uri.toString());
    if (old != null) {
      yield old.bytes;
      if (old.isFresh(freshness)) return;
    }
    final update = await _sharedRefresh(uri, old);
    if (update != null && !identical(update.bytes, old?.bytes))
      yield update.bytes;
  }

  Future<CacheEntry?> _refresh(Uri uri, CacheEntry? old) async {
    if (_downloads >= 4) {
      final slot = Completer<void>();
      _waiting.add(slot);
      await slot.future;
    } else {
      _downloads++;
    }
    try {
      final entry = await _download(uri, old);
      if (entry == null) return null;
      if (!identical(entry.bytes, old?.bytes) &&
          !await _validImage(entry.bytes).timeout(const Duration(seconds: 4))) {
        return null;
      }
      _forgetPrepared(uri);
      if (entry.persist) {
        await _disk.write(uri.toString(), entry);
      } else {
        await _disk.remove(uri.toString());
      }
      return entry;
    } catch (_) {
      return null;
    } finally {
      if (_waiting.isEmpty) {
        _downloads--;
      } else {
        _waiting.removeAt(0).complete();
      }
    }
  }

  static Future<bool> _validImage(Uint8List bytes) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      try {
        return descriptor.width > 0 &&
            descriptor.height > 0 &&
            descriptor.width * descriptor.height <= 25000000;
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
  }

  Future<void> invalidate(Uri uri) {
    _forgetPrepared(uri);
    return _disk.remove(uri.toString());
  }
}
