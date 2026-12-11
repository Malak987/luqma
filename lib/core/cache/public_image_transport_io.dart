import 'dart:io';
import 'dart:typed_data';

import 'cache_entry.dart';

const _maxImageBytes = 5 * 1024 * 1024;
const _deadline = Duration(seconds: 12);

Future<CacheEntry?> fetchPublicImage(Uri uri, CacheEntry? cached) async {
  final client = HttpClient()..connectionTimeout = _deadline;
  try {
    return await _download(client, uri, cached).timeout(_deadline);
  } finally {
    client.close(force: true);
  }
}

Future<CacheEntry?> _download(
    HttpClient client, Uri uri, CacheEntry? cached) async {
  final request = await client.getUrl(uri);
  // Do not let the server redirect a shared public download to another origin
  // or scheme. No credentials, cookies or API authorization are attached.
  request.followRedirects = false;
  if (cached?.etag case final etag?) {
    request.headers.set(HttpHeaders.ifNoneMatchHeader, etag);
  }
  if (cached?.lastModified case final modified?) {
    request.headers.set(HttpHeaders.ifModifiedSinceHeader, modified);
  }
  final response = await request.close();
  final now = DateTime.now().toUtc();
  final persist = response.headers
          .value(HttpHeaders.cacheControlHeader)
          ?.toLowerCase()
          .contains('no-store') !=
      true;
  if (response.statusCode == 304 && cached != null) {
    return CacheEntry(cached.bytes, now,
        etag: cached.etag, lastModified: cached.lastModified, persist: persist);
  }
  if (response.statusCode != 200 ||
      response.headers.contentType?.primaryType != 'image' ||
      response.contentLength > _maxImageBytes) return null;

  final buffer = BytesBuilder(copy: false);
  await for (final chunk in response) {
    if (buffer.length + chunk.length > _maxImageBytes) return null;
    buffer.add(chunk);
  }
  final bytes = buffer.takeBytes();
  if (bytes.isEmpty) return null;
  return CacheEntry(bytes, now,
      persist: persist,
      etag: response.headers.value(HttpHeaders.etagHeader),
      lastModified: response.headers.value(HttpHeaders.lastModifiedHeader));
}
