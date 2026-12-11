import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/cache/public_cache.dart';
import 'package:luqma_app/core/cache/public_catalog_cache.dart';

void main() {
  late Directory directory;
  late PublicDiskCache disk;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('luqma-catalog-');
    disk = PublicDiskCache('test', directory: directory, maxBytes: 4096);
  });
  tearDown(() => directory.delete(recursive: true));

  Future<void> seed(String value, {Duration age = Duration.zero}) => disk.write(
      'catalog',
      CacheEntry(Uint8List.fromList(utf8.encode(jsonEncode(value))),
          DateTime.now().toUtc().subtract(age),
          etag: '"menu-one"'));

  Response<Object?> response(Object? value, {int status = 200}) =>
      Response<Object?>(
          data: value, requestOptions: RequestOptions(), statusCode: status);

  Future<String> read(PublicCatalogCache cache,
          Future<Response<Object?>> Function(CacheEntry?) fetch,
          {bool background = false}) =>
      cache.read(
        key: 'catalog',
        freshness: const Duration(minutes: 5),
        parse: (value) => value as String,
        fetch: fetch,
        refreshInBackground: background,
      );

  test('a new cache instance reads a fresh snapshot offline', () async {
    await seed('known');
    final freshDisk =
        PublicDiskCache('test', directory: directory, maxBytes: 4096);
    expect(
        await read(PublicCatalogCache(disk: freshDisk),
            (_) async => throw StateError('Should not request')),
        'known');
  });

  test('a stale snapshot returns before revalidation and shares its request',
      () async {
    await seed('known', age: const Duration(hours: 1));
    final cache = PublicCatalogCache(disk: disk);
    final completed = Completer<Response<Object?>>();
    int requests = 0;
    Future<Response<Object?>> fetch(CacheEntry? entry) {
      requests++;
      expect(PublicCatalogCache.validators(entry).headers?['If-None-Match'],
          '"menu-one"');
      return completed.future;
    }

    expect(await read(cache, fetch, background: true), 'known');
    expect(await read(cache, fetch, background: true), 'known');
    expect(requests, 1);
    final refreshed = read(cache, fetch);
    completed.complete(response('updated'));
    expect(await refreshed, 'updated');
    expect(await read(PublicCatalogCache(disk: disk), fetch), 'updated');
    expect(requests, 1);
  });

  test('failed or malformed revalidation keeps the valid stale snapshot',
      () async {
    await seed('known', age: const Duration(hours: 1));
    final cache = PublicCatalogCache(disk: disk);
    expect(await read(cache, (_) async => response({'broken': true})), 'known');
    expect(
        await read(cache, (_) async => throw StateError('offline')), 'known');
  });

  test('corrupt entries are replaced and a 304 refreshes a valid entry',
      () async {
    await seed('corrupt-me');
    final file = directory.listSync().single as File;
    await file.writeAsString('unreadable');
    final cache = PublicCatalogCache(disk: disk);
    expect(
        await read(cache, (old) async {
          expect(old, isNull);
          return response('new');
        }),
        'new');
    await seed('known', age: const Duration(hours: 1));
    expect(
        await read(cache, (_) async => response(null, status: 304)), 'known');
    expect((await disk.read('catalog'))?.isFresh(const Duration(minutes: 1)),
        true);
  });

  test('disk evicts entries beyond its byte budget', () async {
    final bytes = Uint8List(2700);
    await disk.write('old', CacheEntry(bytes, DateTime.utc(2025)));
    await (directory.listSync().single as File)
        .setLastModified(DateTime.utc(2025));
    await disk.write('new', CacheEntry(bytes, DateTime.now()));
    expect(await disk.read('old'), isNull);
    expect((await disk.read('new'))?.bytes.length, 2700);
  });
}
