import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/utils/untrusted_resource.dart';

void main() {
  const api = 'https://luqma-api.runasp.net';

  test('https launch refuses cleartext, credentials, and other schemes', () {
    expect(
      UntrustedResource.httpsLaunchUri('https://ipn.eg/pay')?.host,
      'ipn.eg',
    );
    for (final raw in <String?>[
      null,
      '',
      'http://example.test/a',
      'javascript:alert(1)',
      'intent://example.test',
      'file:///tmp/a',
      'https://user:secret@example.test/a',
      'https://example.test:8443/a',
      'https:///missing',
      'not a url',
    ]) {
      expect(UntrustedResource.httpsLaunchUri(raw), isNull, reason: '$raw');
    }
  });

  test('dialer accepts a phone number and refuses embedded schemes', () {
    expect(UntrustedResource.dialUri(' 010 1234-5678 ')?.path, '01012345678');
    expect(UntrustedResource.dialUri('+20 (10) 1234-5678')?.path, '+201012345678');
    for (final raw in <String?>[
      null,
      '',
      '123',
      'tel:01012345678',
      '01012345678;intent',
      '01012345678\n010',
      '+',
    ]) {
      expect(UntrustedResource.dialUri(raw), isNull, reason: '$raw');
    }
  });

  test('image URLs stay https and relative paths stay on the API host', () {
    final base = Uri.parse(api);
    expect(
      UntrustedResource.imageUrl('/uploads/a.png', apiBase: base),
      '$api/uploads/a.png',
    );
    expect(
      UntrustedResource.imageUrl('https://cdn.example.test/a.png', apiBase: base),
      'https://cdn.example.test/a.png',
    );
    for (final raw in <String?>[
      null,
      '',
      'http://cdn.example.test/a.png',
      'https://user@cdn.example.test/a.png',
      '//evil.example/a.png',
      '../secret',
      'javascript:alert(1)',
      'https://cdn.example.test/bad image.png',
    ]) {
      expect(UntrustedResource.imageUrl(raw, apiBase: base), isNull, reason: '$raw');
    }
  });
}
