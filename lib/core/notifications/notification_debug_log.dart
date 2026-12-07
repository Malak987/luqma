import 'package:flutter/foundation.dart';

import '../../features/catalog/domain/queries/catalog_identifiers.dart';

enum FcmDebugStage {
  received('[LUQMA_FCM_RECEIVED]'),
  tap('[LUQMA_FCM_TAP]'),
  parse('[LUQMA_FCM_PARSE]'),
  route('[LUQMA_FCM_ROUTE]');

  const FcmDebugStage(this.prefix);
  final String prefix;
}

bool get androidFcmDebugEnabled =>
    kDebugMode && !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

void fcmDebug(FcmDebugStage stage, String event) {
  if (androidFcmDebugEnabled) debugPrint('${stage.prefix} $event');
}

// Payload keys are untrusted too. Report familiar contract spellings and count
// any other keys without emitting their contents.
const _knownKeys = {
  'version', 'payloadVersion', 'payload_version', 'Version',
  'type', 'notificationType', 'notification_type', 'Type', 'event', 'eventType',
  'recipientUserId', 'recipient_user_id', 'RecipientUserId', 'userId', 'UserId',
  'customerId', 'CustomerId', 'customerUserId', 'recipientId', 'recipient',
  'orderId', 'order_id', 'OrderId', 'orderID', 'OrderID', 'order',
  'restaurantId', 'storeId', 'productId', 'menuItemId',
  'status', 'orderStatus', 'data', 'payload', 'body', 'title', 'click_action',
};

String _safeType(Object? value) => switch (value) {
  'general' || 'order_status' || 'order_accepted' || 'order_preparing' ||
  'order_delivering' || 'order_delivered' || 'restaurant_offer' ||
  'restaurant_new' || 'product_offer' => value as String,
  'order_status_changed' || 'orderStatusChanged' || 'OrderStatusChanged' ||
  'OrderStatus' || 'order_ready' || 'order_cancelled' =>
    'unsupported_${value as String}',
  null => 'null',
  String() => 'unsupported_string',
  _ => 'not_a_string',
};

String _safeVersion(Object? value) => switch (value) {
  '1' => 'string_1',
  1 => 'numeric_1',
  null => 'null',
  String() => 'unsupported_string',
  num() => 'unsupported_number',
  _ => 'unsupported_type',
};

String _idState(Map<String, dynamic> data, String key) {
  if (!data.containsKey(key)) return 'missing';
  final value = data[key];
  return value is String && isCatalogId(value) ? 'valid_uuid' : 'invalid_uuid';
}

void fcmDebugData(
  FcmDebugStage stage,
  String source,
  Map<String, dynamic> data, {
  String? authenticatedOwner,
  bool? hasNotification,
  String? clickAction,
}) {
  if (!androidFcmDebugEnabled) return;
  final keys = data.keys.where(_knownKeys.contains).toList()..sort();
  final recipientState = _idState(data, 'recipientUserId');
  final recipientMatch = authenticatedOwner == null ||
          recipientState != 'valid_uuid'
      ? 'unchecked'
      : (data['recipientUserId'] as String).toLowerCase() ==
          authenticatedOwner.toLowerCase()
        ? 'match'
        : 'mismatch';
  fcmDebug(stage, '$source keyCount=${data.length} keys=$keys '
      'redactedKeyCount=${data.length - keys.length} '
      'type=${data.containsKey('type') ? _safeType(data['type']) : 'missing'} '
      'version=${data.containsKey('version') ? _safeVersion(data['version']) : 'missing'} '
      'orderId=${_idState(data, 'orderId')} recipientUserId=$recipientState '
      'recipientMatch=$recipientMatch'
      '${hasNotification == null ? '' :
          ' hasNotification=$hasNotification clickAction=${_safeClickAction(clickAction)}'}');
}

String _safeClickAction(String? action) => switch (action) {
  null || '' => 'none',
  'android.intent.action.MAIN' => 'MAIN',
  'android.intent.action.VIEW' => 'VIEW',
  'FLUTTER_NOTIFICATION_CLICK' => 'FLUTTER_NOTIFICATION_CLICK',
  _ => 'other',
};
