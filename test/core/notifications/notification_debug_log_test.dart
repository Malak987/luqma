import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/notifications/notification_debug_log.dart';

void main() {
  late List<String> logged;
  setUp(() {
    final originalPrinter = debugPrint;
    final originalPlatform = debugDefaultTargetPlatformOverride;
    addTearDown(() {
      debugPrint = originalPrinter;
      debugDefaultTargetPlatformOverride = originalPlatform;
    });
    logged = [];
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    debugPrint = (message, {wrapWidth}) {
      if (message != null) logged.add(message);
    };
  });

  test('prints contract and UUID checks without exposing keys or values', () {
    const owner = 'e0e75c70-d586-4d0f-b714-7ba85a64e5b3';
    const order = '681f48a9-47c8-4bce-95ab-7227cb6e4fa5';
    fcmDebugData(FcmDebugStage.received, 'onMessage', {
      'version': '1',
      'type': 'order_status',
      'orderId': order,
      'recipientUserId': owner.toUpperCase(),
      'OrderId': 'alias-value',
      'title': 'private title',
      'unknown-private-key': 'private value',
    }, authenticatedOwner: owner);
    final output = logged.single;
    expect(output, startsWith('[LUQMA_FCM_RECEIVED] onMessage'));
    expect(output, contains('OrderId'));
    expect(output, contains('redactedKeyCount=1'));
    expect(output, contains('type=order_status version=string_1'));
    expect(output, contains('orderId=valid_uuid recipientUserId=valid_uuid'));
    expect(output, contains('recipientMatch=match'));
    for (final secret in [
      owner, owner.toUpperCase(), order, 'alias-value', 'private title',
      'unknown-private-key', 'private value',
    ]) {
      expect(output, isNot(contains(secret)));
    }
  });

  test('distinguishes numeric version, unsupported type, and invalid UUID', () {
    fcmDebugData(FcmDebugStage.parse, 'verified_tap', {
      'version': 1,
      'type': 'private unrecognized value',
      'orderId': 'not-a-uuid',
    });
    expect(logged.single, contains('type=unsupported_string version=numeric_1'));
    expect(logged.single, contains('orderId=invalid_uuid recipientUserId=missing'));
    expect(logged.single, isNot(contains('private unrecognized value')));
  });

  test('reports known click actions and redacts arbitrary ones', () {
    fcmDebugData(FcmDebugStage.received, 'background_handler', {},
        hasNotification: true, clickAction: 'FLUTTER_NOTIFICATION_CLICK');
    fcmDebugData(FcmDebugStage.received, 'background_handler', {},
        hasNotification: true, clickAction: 'custom-action-with-private-value');
    expect(logged.first, contains('clickAction=FLUTTER_NOTIFICATION_CLICK'));
    expect(logged.last, contains('clickAction=other'));
    expect(logged.last, isNot(contains('custom-action-with-private-value')));
  });

  test('suppresses diagnostics outside Android', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    fcmDebugData(FcmDebugStage.received, 'onMessage', {'type': 'order_status'});
    fcmDebug(FcmDebugStage.route, 'navigation_dispatched');
    expect(logged, isEmpty);
  });
}
