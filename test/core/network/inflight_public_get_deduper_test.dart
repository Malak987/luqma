import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/network/inflight_request_gate.dart';

void main() {
  test('simultaneous callers share one future and the next call runs again', () async {
    final gate = InFlightRequestGate();
    var calls = 0;
    final firstGate = Completer<void>();

    Future<int> load() => gate.share('stores?page=1', () async {
          calls++;
          await firstGate.future;
          return calls;
        });

    final first = load();
    final second = load();
    await Future<void>.delayed(Duration.zero);
    expect(calls, 1);
    firstGate.complete();
    expect(await Future.wait([first, second]), [1, 1]);

    var later = 0;
    expect(await gate.share('stores?page=1', () async {
      later++;
      return 7;
    }), 7);
    expect(later, 1);
  });

  test('different keys are not shared', () async {
    final gate = InFlightRequestGate();
    var calls = 0;
    Future<int> load(String key) => gate.share(key, () async => ++calls);
    expect(await Future.wait([load('a'), load('b')]), [1, 2]);
  });
}
