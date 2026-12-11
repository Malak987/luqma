import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/cache/public_image_cache.dart';
import 'package:luqma_app/core/widgets/app_network_image.dart';

void main() {
  Future<void> pumpImage(WidgetTester tester, String? url) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SizedBox.square(
      dimension: 100,
      child: AppNetworkImage(
          url: url,
          placeholder:
              const ColoredBox(key: Key('image_fallback'), color: Colors.grey)),
    ))));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'missing, invalid and non-HTTP artwork stays bounded with fallback',
      (tester) async {
    for (final url in <String?>[
      null,
      '',
      '  ',
      '/relative.png',
      'ftp://example.test/a.png',
      'https:///missing.png',
      'https://example.test/bad image.png',
      'https://[bad',
      'http://example.test/cleartext.png',
      'https://user:secret@example.test/a.png',
      'https://example.test:8443/a.png',
    ]) {
      await pumpImage(tester, url);
      expect(find.byKey(const Key('image_fallback')), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('HTTPS artwork uses a bounded placeholder until bytes arrive',
      (tester) async {
    await pumpImage(tester, '  https://example.test/store.png  ');
    final image = tester.widget<AppNetworkImage>(find.byType(AppNetworkImage));
    expect(image.fit, BoxFit.cover);
    expect(find.byKey(const Key('image_fallback')), findsOneWidget);
    expect(tester.getSize(find.byType(AppNetworkImage)), const Size(100, 100));
    expect(tester.takeException(), isNull);
  });

  test('public image resolution limits relative URLs to the API origin', () {
    expect(publicImageUri('/uploads/photo.jpg', allowRelative: true)?.path,
        '/uploads/photo.jpg');
    expect(publicImageUri('//example.test/uploads/photo.jpg', allowRelative: true),
        isNull);
    expect(publicImageUri('https://example.test/photo.jpg#old')?.toString(),
        'https://example.test/photo.jpg');
  });
}
