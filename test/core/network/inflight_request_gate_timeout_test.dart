import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/network/inflight_request_gate.dart';

void main() {
  test('timed out, failed and cancelled reads leave the key reusable',
      () async {
    final gate = InFlightRequestGate(timeout: const Duration(milliseconds: 30));
    final old = Completer<int>();
    final first = gate.share('public', () => old.future);
    final duplicate = gate.share<int>('public', () async => 3);
    await Future.wait([
      expectLater(first, throwsA(isA<TimeoutException>())),
      expectLater(duplicate, throwsA(isA<TimeoutException>())),
    ]);
    final newRead = Completer<int>();
    final next = gate.share('public', () => newRead.future);
    old.complete(40);
    final same = gate.share('public', () async => 50);
    newRead.complete(2);
    expect(await next, 2);
    expect(await same, 2);
    await expectLater(
        gate.share<int>('public', () async => throw StateError('cancelled')),
        throwsStateError);
    expect(await gate.share('public', () async => 4), 4);
  });

  test('query keys distinguish an embedded filter from an actual filter', () {
    expect(catalogReadKey('/stores', {'search': 'q&page=2'}),
        isNot(catalogReadKey('/stores', {'search': 'q', 'page': 2})));
    expect(catalogReadKey('/stores', {'page': 2, 'search': 'q'}),
        catalogReadKey('/stores', {'search': 'q', 'page': 2}));
  });
}
