import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/features/splash/presentation/pages/splash_page.dart';
import 'package:luqma_app/main.dart';

void main() {
  testWidgets('startup draws the branded splash while local setup hangs',
      (tester) async {
    final initialization = Completer<void>();
    int attempts = 0;
    await tester.pumpWidget(LuqmaStartup(configure: () {
      attempts++;
      return initialization.future;
    }));
    expect(attempts, 1);
    expect(find.byType(SplashPage), findsOneWidget);

    await tester.pump(const Duration(seconds: 11));
    expect(find.byType(SplashPage), findsOneWidget);
    expect(find.byType(LuqmaStartup), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    initialization.complete();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
