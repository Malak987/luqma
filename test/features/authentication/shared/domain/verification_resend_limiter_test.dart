import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/error/failures.dart';
import 'package:luqma_app/core/localization/translations/auth_translations.dart';
import 'package:luqma_app/features/authentication/shared/domain/verification_resend_limiter.dart';

void main() {
  const reset = VerificationOperation.passwordReset;
  const verify = VerificationOperation.emailVerification;
  const email = 'test@example.test';
  late DateTime now;
  late String? persisted;
  late VerificationResendLimiter limiter;

  VerificationResendLimiter open() => VerificationResendLimiter(
        read: () async => persisted,
        write: (value) async {
          persisted = value;
        },
        clock: () => now,
      );

  setUp(() async {
    now = DateTime.utc(2026);
    persisted = null;
    limiter = open();
    await limiter.ready;
  });

  test('initial request and five resends survive restart, then stay locked',
      () async {
    Future<bool> request() async => true;
    expect(await limiter.send(reset, ' TEST@EXAMPLE.TEST ', request), isTrue);
    for (final delay in const [
      Duration(seconds: 60),
      Duration(minutes: 2),
      Duration(minutes: 10),
      Duration(hours: 1),
      Duration(hours: 6)
    ]) {
      limiter = open();
      await limiter.ready;
      expect(limiter.status(reset, email).seconds, delay.inSeconds);
      expect(await limiter.send(reset, email, request), isNull);
      now = now.add(delay);
      expect(await limiter.send(reset, email, request), isTrue);
    }
    now = now.add(const Duration(days: 7));
    limiter = open();
    await limiter.ready;
    expect(
        limiter.status(reset, email), (seconds: 0, remaining: 0, locked: true));
    expect(await limiter.send(reset, email, request), isNull);
    expect(await limiter.send(verify, email, request), isTrue);
    expect(await limiter.send(reset, 'other@example.test', request), isTrue);
    await limiter.complete(reset, email);
    expect(await limiter.send(reset, email, request), isTrue);
  });

  test('long waits display hours in both languages', () {
    for (final locale in const [Locale('ar'), Locale('en')]) {
      final copy = AuthTranslations(locale);
      expect(copy.verificationCooldown(60), contains('01:00'));
      expect(copy.verificationCooldown(3600), contains('1:00:00'));
      expect(copy.verificationCooldown(21600), contains('6:00:00'));
    }
  });

  test('HTTP 429 extends the wait and a backward clock does not remove it',
      () async {
    await expectLater(
        limiter.send<void>(reset, email, () async {
          throw const FailureException(Failure(
            FailureCode.validation,
            retryAfter: Duration(minutes: 5),
          ));
        }),
        throwsA(isA<FailureException>()));
    expect(limiter.status(reset, email).seconds, 300);
    now = now.subtract(const Duration(minutes: 3));
    limiter = open();
    await limiter.ready;
    expect(limiter.status(reset, email).seconds, 300);
  });

  test('prior registration sends no new message and reservations are exclusive',
      () async {
    await limiter.begin(verify, email);
    now = now.add(const Duration(minutes: 1));
    final pending = Completer<bool>();
    final first = limiter.send(verify, email, () => pending.future);
    expect(await limiter.send(verify, email, () async => true), isNull);
    pending.complete(true);
    expect(await first, isTrue);
    expect(limiter.status(verify, email).remaining, 4);
  });
}
