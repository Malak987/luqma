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

  Stream<Uint8List> watch(Uri uri, Duration freshness) async* {
    final key = uri.toString();
    final old = await _disk.read(key);
    if (old != null) {
      yield old.bytes;
      if (old.isFresh(freshness)) return;
    }
    final update = await (_pending[key] ??= _refresh(uri, old).whenComplete(() {
      _pending.remove(key);
    }));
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

  Future<void> invalidate(Uri uri) => _disk.remove(uri.toString());
}
