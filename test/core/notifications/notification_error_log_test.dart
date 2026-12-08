import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/notifications/notification_error_log.dart';

void main() {
  late List<String> messages;
  setUp(() {
    final originalPrint = debugPrint;
    final originalPlatform = debugDefaultTargetPlatformOverride;
    addTearDown(() {
      debugPrint = originalPrint;
      debugDefaultTargetPlatformOverride = originalPlatform;
    });
    messages = [];
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    debugPrint = (message, {wrapWidth}) {
      if (message != null) messages.add(message);
    };
  });

  test('reports only fixed safe categories for Android failures', () {
    for (final error in AndroidFcmError.values) {
      reportAndroidFcmError(error);
    }
    expect(messages, hasLength(AndroidFcmError.values.length));
    expect(messages.toSet(), hasLength(messages.length));
    final category = RegExp(r'^\[Luqma Android FCM\] [a-z_]+$');
    expect(messages.every(category.hasMatch), isTrue);
    expect(messages, contains('[Luqma Android FCM] remote_cold_launch_read_failed'));
    expect(messages,
        contains('[Luqma Android FCM] notification_destination_lookup_failed'));
  });

  test('suppresses Android errors on other platforms', () {
    for (final platform in [TargetPlatform.iOS, TargetPlatform.linux]) {
      debugDefaultTargetPlatformOverride = platform;
      reportAndroidFcmError(AndroidFcmError.firebaseInitializationFailed);
    }
    expect(messages, isEmpty);
  });
}
