import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'notification_debug_log.dart';

typedef PushProject = ({String? projectId, String messagingSenderId});

/// Flutter plugin boundary for the notification lifecycle.
class PushNotificationPlatform {
  final _local = FlutterLocalNotificationsPlugin();

  static const channelId = 'luqma_customer_updates';
  static const _icon = 'ic_luqma_notification';

  Future<PushProject> initializeFirebase() async {
    final options = (await Firebase.initializeApp()).options;
    return (projectId: options.projectId, messagingSenderId: options.messagingSenderId);
  }

  Future<void> initializePresentation({
    required Future<void> Function(RemoteMessage) onBackground,
    required void Function(String?) onLocalTap,
    required bool ios,
  }) async {
    FirebaseMessaging.onBackgroundMessage(onBackground);
    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(_icon),
        iOS: DarwinInitializationSettings(requestAlertPermission: false,
          requestBadgePermission: false, requestSoundPermission: false),
      ),
      onDidReceiveNotificationResponse: (response) {
        fcmDebug(FcmDebugStage.tap,
            'local_callback hasPayload=${response.payload?.isNotEmpty == true}');
        onLocalTap(response.payload);
      },
    );
    await _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(const AndroidNotificationChannel(
      channelId, 'Luqma', importance: Importance.high,
    ));
    if (ios) {
      await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(
        alert: false, badge: false, sound: false,
      );
    }
  }

  Stream<String> get tokenChanges => FirebaseMessaging.instance.onTokenRefresh;
  Stream<RemoteMessage> get messages => FirebaseMessaging.onMessage;
  Stream<RemoteMessage> get openedMessages => FirebaseMessaging.onMessageOpenedApp;
  Future<RemoteMessage?> initialMessage() => FirebaseMessaging.instance.getInitialMessage();

  Future<String?> localLaunchPayload() async {
    final launch = await _local.getNotificationAppLaunchDetails();
    fcmDebug(FcmDebugStage.tap, 'local_launch_details '
        'didLaunch=${launch?.didNotificationLaunchApp == true} '
        'hasPayload=${launch?.notificationResponse?.payload?.isNotEmpty == true}');
    return launch?.didNotificationLaunchApp == true
        ? launch?.notificationResponse?.payload : null;
  }

  Future<AuthorizationStatus> permission() async =>
      (await FirebaseMessaging.instance.getNotificationSettings()).authorizationStatus;
  Future<AuthorizationStatus> requestPermission() async =>
      (await FirebaseMessaging.instance.requestPermission()).authorizationStatus;
  Future<void> setAutoInitEnabled(bool value) => FirebaseMessaging.instance.setAutoInitEnabled(value);
  Future<String?> getApnsToken() => FirebaseMessaging.instance.getAPNSToken();
  Future<String?> getToken() => FirebaseMessaging.instance.getToken();
  Future<void> deleteToken() => FirebaseMessaging.instance.deleteToken();

  Future<void> show(int id, RemoteNotification notice, String payload) =>
      _local.show(
        id: id,
        title: notice.title,
        body: notice.body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(channelId, 'Luqma',
            icon: _icon, importance: Importance.high, priority: Priority.high),
          iOS: DarwinNotificationDetails(),
        ),
        payload: payload,
      );

  Future<void> cancel(int id) => _local.cancel(id: id);
  Future<void> cancelAll() => _local.cancelAll();
}
