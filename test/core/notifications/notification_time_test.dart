import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/notifications/notification_time.dart';

void main() {
  test('server time wins and genuine historical events keep their date', () {
    final date = notificationEventTime(
      createdAt: '2023-07-07T12:30:00+03:00',
      sentTime: DateTime.utc(2026),
      receivedAt: DateTime.utc(2026, 1, 2),
    )!;
    expect(date, DateTime.utc(2023, 7, 7, 9, 30));
    expect(date.toLocal().toUtc(), date);
    expect(notificationEventTime(createdAt: '2026-01-07T12:30:00+02:00'),
        DateTime.utc(2026, 1, 7, 10, 30));
  });

  test('Unix seconds and milliseconds represent the same instant', () {
    final date = DateTime.utc(2026, 7, 7);
    expect(notificationEventTime(createdAt: date.millisecondsSinceEpoch), date);
    expect(
        notificationEventTime(
            createdAt: '${date.millisecondsSinceEpoch ~/ 1000}'),
        date);
  });

  test('invalid dates use sent time, then explicit receipt, or stay unknown',
      () {
    final received = DateTime.utc(2026, 6);
    for (final invalid in [
      '2026-02-31T10:00:00Z',
      '2023-01-07T11:00:00',
      '2026-12-31T24:00:00Z',
      'bad date'
    ]) {
      expect(notificationEventTime(createdAt: invalid), isNull);
      expect(notificationEventTime(createdAt: invalid, receivedAt: received),
          received);
      expect(
          notificationEventTime(
              createdAt: invalid,
              sentTime: received.subtract(const Duration(seconds: 1)),
              receivedAt: received),
          received.subtract(const Duration(seconds: 1)));
    }
  });
}
