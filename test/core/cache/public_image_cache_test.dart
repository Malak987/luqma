import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/cache/public_cache.dart';
import 'package:luqma_app/core/cache/public_image_cache.dart';

void main() {
  final uri = Uri.parse('https://example.test/old.png');
  final changed = Uri.parse('https://example.test/new.png');
  late Directory folder;
  late PublicDiskCache disk;
  late Uint8List first;
  late Uint8List second;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('luqma-images-');
    disk = PublicDiskCache('images', directory: folder, maxBytes: 1024 * 1024);
    first = await File('assets/category_icons/food.png').readAsBytes();
    second = await File('assets/app_icon/luqma_app_icon.png').readAsBytes();
  });
  tearDown(() => folder.delete(recursive: true));

  test('startup hands cached bytes to the widget without another download',
      () async {
    await disk.write(uri.toString(), CacheEntry(first, DateTime.now()));
    var calls = 0;
    final cache = PublicImageCache(
        disk: disk,
        download: (_, __) async {
          calls++;
          throw StateError('offline');
        });
    final prepared = await cache.prepare(uri);
    expect(prepared, first);
    expect(cache.preparedBytes(uri), same(prepared));
    expect(
        await cache.watch(uri, const Duration(days: 7)).single, same(prepared));
    expect(calls, 0);
    expect(await cache.prepare(changed), isNull);
    expect(cache.preparedBytes(changed), isNull);
    expect(calls, 1);
  });

  test('coalesces concurrent downloads and persists by exact image URL',
      () async {
    int calls = 0;
    final pending = Completer<CacheEntry?>();
    final cache = PublicImageCache(
        disk: disk,
        download: (_, __) {
          calls++;
          return pending.future;
        });
    final left = cache.watch(uri, const Duration(days: 7)).single;
    final right = cache.watch(uri, const Duration(days: 7)).single;
    pending.complete(CacheEntry(first, DateTime.now()));
    expect(await left, first);
    expect(await right, first);
    expect(calls, 1);
    final reopened = PublicImageCache(
        disk: disk,
        download: (url, _) async {
          expect(url, changed);
          return CacheEntry(second, DateTime.now());
        });
    expect(await reopened.watch(uri, const Duration(days: 7)).single, first);
    expect(
        await reopened.watch(changed, const Duration(days: 7)).single, second);
  });

  test('stale bytes display before replacement and failures preserve them',
      () async {
    await disk.write(
        uri.toString(), CacheEntry(first, DateTime.utc(2023), etag: 'older'));
    final invalid = PublicImageCache(
        disk: disk,
        download: (_, old) async {
          expect(old?.etag, 'older');
          return CacheEntry(Uint8List.fromList([1, 2, 3]), DateTime.now());
        });
    expect(await invalid.watch(uri, const Duration(days: 7)).single, first);
    final updated = PublicImageCache(
        disk: disk,
        download: (_, old) async {
          expect(old?.etag, 'older');
          return CacheEntry(second, DateTime.now(), etag: 'newer');
        });
    expect(await updated.watch(uri, const Duration(days: 7)).toList(),
        [first, second]);
    final offline =
        PublicImageCache(disk: disk, download: (_, __) async => null);
    expect(await offline.watch(uri, const Duration(days: 7)).single, second);
    expect(
        await offline.watch(changed, const Duration(days: 7)).isEmpty, isTrue);
  });
}
