import 'package:flutter/foundation.dart';

/// Fixed error categories only. Never pass Firebase errors or payloads here.
enum AndroidFcmError {
  firebaseProjectMismatch('firebase_project_mismatch'),
  tokenRefreshFailed('token_refresh_failed'),
  notificationLaunchReadFailed('notification_launch_read_failed'),
  firebaseConfigurationMissing('firebase_configuration_missing'),
  firebaseInitializationFailed('firebase_initialization_failed'),
  notificationSyncStepFailed('notification_sync_step_failed'),
  notificationPermissionDenied('notification_permission_denied'),
  tokenGenerationFailed('token_generation_failed'),
  notificationBindingReadFailed('notification_binding_read_failed'),
  notificationBindingWriteFailed('notification_binding_write_failed'),
  backendTokenSyncNetworkFailed('backend_token_sync_network_failed'),
  backendTokenSyncAuthFailed('backend_token_sync_auth_failed'),
  backendTokenSyncRejected('backend_token_sync_rejected'),
  backendTokenSyncFailed('backend_token_sync_failed'),
  notificationBindingClearFailed('notification_binding_clear_failed'),
  notificationTapBindingReadFailed('notification_tap_binding_read_failed'),
  foregroundPresentationFailed('foreground_presentation_failed'),
  backgroundFirebaseInitializationFailed('background_firebase_initialization_failed'),
  remoteColdLaunchReadFailed('remote_cold_launch_read_failed'),
  verifiedTapFailed('verified_tap_failed'),
  legacyOrderLookupFailed('legacy_order_lookup_failed'),
  notificationDestinationLookupFailed('notification_destination_lookup_failed');

  const AndroidFcmError(this.code);
  final String code;
}

void reportAndroidFcmError(AndroidFcmError error) {
  if (kDebugMode && !kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    debugPrint('[Luqma Android FCM] ${error.code}');
  }
}
