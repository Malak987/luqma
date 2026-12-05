import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/authentication/presentation/cubit/auth_session_cubit.dart';
import '../../features/authentication/presentation/cubit/auth_session_state.dart';
import '../error/failures.dart';
import '../storage/secure_storage_service.dart';
import 'fcm_token_remote_data_source.dart';
import 'notification_tap_router.dart';

/// Notification messages are displayed by the OS in the background. Data-only
/// messages need a verified payload/audience contract before they are displayed.
@pragma('vm:entry-point')
Future<void> luqmaBackgroundMessage(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) await Firebase.initializeApp();
  } catch (_) {
    // Optional native configuration or a transient platform failure.
  }
}

typedef _Session = ({String userId, String credential});

class PushNotificationsService with WidgetsBindingObserver {
  PushNotificationsService({
    required AuthSessionCubit auth,
    required SecureStorageService storage,
    required SharedPreferences preferences,
    required FcmTokenRemoteDataSource tokens,
    required NotificationTapRouter router,
  }) : _auth = auth, _storage = storage, _preferences = preferences,
       _tokens = tokens, _router = router;

  static const _ownerKey = 'push_installation_owner';
  static const _rotateKey = 'push_rotation_pending';
  static const _askedKey = 'push_permission_requested';
  static const _channelId = 'luqma_customer_updates';
  static const _icon = 'ic_luqma_notification';

  final AuthSessionCubit _auth;
  final SecureStorageService _storage;
  final SharedPreferences _preferences;
  final FcmTokenRemoteDataSource _tokens;
  final NotificationTapRouter _router;
  final _local = FlutterLocalNotificationsPlugin();
  final _subscriptions = <StreamSubscription<dynamic>>[];
  final _messages = <String>{};
  final _taps = <String>{};
  final _foregroundUpdates = StreamController<void>.broadcast();
  Stream<void> get foregroundUpdates => _foregroundUpdates.stream;

  FirebaseMessaging? _messaging;
  ({String user, String token})? _synced;
  ({String owner, Map<String, dynamic> data, String? id})? _launchTap;
  CancelToken? _pendingRequest;
  Timer? _retry;
  int _attempt = 0;
  int _epoch = 0;
  int _accountEpoch = 0;
  int _notificationId = 0;
  bool _started = false;
  bool _ending = false;
  bool _disposed = false;
  bool _ready = false;
  bool _rotating = false;
  bool _running = false;
  bool _queued = false;
  bool _enabledForSession = false;

  bool get _iOS => defaultTargetPlatform == TargetPlatform.iOS;
  bool get _authenticated => _auth.state.status == AuthSessionStatus.authenticated;
  bool get _foreground {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return lifecycle == null || lifecycle == AppLifecycleState.resumed;
  }

  Future<void> start() async {
    if (_started || _disposed || kIsWeb ||
        (!_iOS && defaultTargetPlatform != TargetPlatform.android)) return;
    _started = true;
    final bootOwner = _preferences.getString(_ownerKey);
    final bootEpoch = _accountEpoch;
    try {
      final app = await Firebase.initializeApp();
      if (_disposed || app.options.projectId != 'luqma-c3766' ||
          app.options.messagingSenderId != '587240620921') return;
      final messaging = _messaging = FirebaseMessaging.instance;
      FirebaseMessaging.onBackgroundMessage(luqmaBackgroundMessage);
      await _local.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings(_icon),
          iOS: DarwinInitializationSettings(requestAlertPermission: false,
            requestBadgePermission: false, requestSoundPermission: false),
        ),
        onDidReceiveNotificationResponse: (response) => _handleLocalTap(response.payload),
      );
      await _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(const AndroidNotificationChannel(
        _channelId, 'Luqma', importance: Importance.high,
      ));
      if (_iOS) {
        await messaging.setForegroundNotificationPresentationOptions(
          alert: false, badge: false, sound: false,
        );
      }
      if (_disposed) return;
      _subscriptions.addAll([
        _auth.stream.listen((state) {
          if (state.status == AuthSessionStatus.authenticated) _ending = false;
          _invalidateSession();
          _schedule();
        }),
        messaging.onTokenRefresh.listen((_) => _schedule(), onError: (_) {}),
        FirebaseMessaging.onMessage.listen((message) => unawaited(_show(message))),
        FirebaseMessaging.onMessageOpenedApp.listen(_handleRemoteTap),
      ]);
      WidgetsBinding.instance.addObserver(this);
      _ready = true;
      _schedule();
      final initial = await messaging.getInitialMessage();
      if (_disposed || bootEpoch != _accountEpoch || bootOwner == null ||
          _rotating || _preferences.getBool(_rotateKey) == true) return;
      if (initial != null) {
        _launchTap = (owner: bootOwner, data: initial.data, id: initial.messageId);
      } else {
        final launch = await _local.getNotificationAppLaunchDetails();
        if (_disposed || bootEpoch != _accountEpoch) return;
        if (launch?.didNotificationLaunchApp == true) {
          _launchTap = _decodeLocalTap(launch?.notificationResponse?.payload);
        }
      }
      _deliverLaunchTap();
    } catch (_) {
      // Firebase is optional until this app has native Firebase configuration.
    }
  }

  /// Called synchronously before credentials are cleared. It never blocks logout.
  void sessionEnding() {
    _ending = true;
    _accountEpoch++;
    final hasOwner = _preferences.getString(_ownerKey) != null;
    _invalidateSession();
    _launchTap = null;
    _messages.clear();
    _taps.clear();
    if (hasOwner || _enabledForSession || _rotating) {
      _rotating = true;
      unawaited(_markRotation());
    }
    if (_ready) unawaited(_clearDelivered());
    _schedule();
  }

  Future<void> _markRotation() async {
    try { await _preferences.setBool(_rotateKey, true); } catch (_) {}
  }

  void _invalidateSession() {
    _epoch++;
    _pendingRequest?.cancel();
    _synced = null;
    _attempt = 0;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _schedule();
  }

  void _schedule() {
    if (!_ready || _disposed) return;
    _retry?.cancel();
    _retry = null;
    _queued = true;
    if (!_running) unawaited(_drain());
  }

  Future<void> _drain() async {
    _running = true;
    try {
      while (_queued && !_disposed) {
        _queued = false;
        try {
          await _sync();
          if (_retry == null) _attempt = 0;
        } on FailureException catch (error) {
          if (error.failure.code == FailureCode.network) _scheduleRetry();
        } catch (_) {
          _scheduleRetry();
        }
      }
    } finally {
      _running = false;
    }
  }

  void _scheduleRetry() {
    if (_disposed || (!_authenticated && !_rotating)) return;
    _retry ??= Timer(Duration(seconds: math.min(300, 4 << math.min(_attempt++, 7))),
      _schedule);
  }

  Future<_Session?> _session(int epoch) async {
    if (!_isCurrent(epoch)) return null;
    final token = await _storage.getToken();
    final user = await _storage.getUserId();
    final expires = DateTime.tryParse(await _storage.getExpiresAt() ?? '');
    if (token == null || token.isEmpty || user == null || user.trim().isEmpty ||
        expires == null || !expires.isAfter(DateTime.now()) ||
        await _storage.getToken() != token || !_isCurrent(epoch)) return null;
    return (userId: user.trim().toLowerCase(), credential: token);
  }

  bool _isCurrent(int epoch) => !_disposed && !_ending && epoch == _epoch && _authenticated;

  Future<void> _sync() async {
    final messaging = _messaging!;
    final epoch = _epoch;
    final session = await _session(epoch);
    final owner = _preferences.getString(_ownerKey);
    final mustRotate = _rotating || _preferences.getBool(_rotateKey) == true ||
        (owner != null && (session != null && session.userId != owner ||
          _auth.state.status == AuthSessionStatus.unauthenticated));
    if (mustRotate) {
      _rotating = true;
      _synced = null;
      _launchTap = null;
      await _markRotation();
      await messaging.setAutoInitEnabled(false);
      _enabledForSession = false;
      await _clearDelivered();
      await messaging.deleteToken();
      await _preferences.remove(_ownerKey);
      await _preferences.remove(_rotateKey);
      _rotating = false;
    }
    if (session == null || !_isCurrent(epoch) || !_foreground) return;

    var settings = await messaging.getNotificationSettings();
    if (!_isCurrent(epoch)) return;
    final canAsk = _iOS ? settings.authorizationStatus == AuthorizationStatus.notDetermined
        : settings.authorizationStatus == AuthorizationStatus.denied ||
          settings.authorizationStatus == AuthorizationStatus.notDetermined;
    if (canAsk && _preferences.getBool(_askedKey) != true) {
      settings = await messaging.requestPermission();
      await _preferences.setBool(_askedKey, true);
    }
    if (!_isCurrent(epoch)) return;
    if (settings.authorizationStatus != AuthorizationStatus.authorized &&
        settings.authorizationStatus != AuthorizationStatus.provisional) return;

    if (!_enabledForSession) {
      _enabledForSession = true;
      try {
        await messaging.setAutoInitEnabled(true);
      } catch (_) {
        _enabledForSession = false;
        rethrow;
      }
    }
    if (!_isCurrent(epoch)) return;
    if (_iOS && (await messaging.getAPNSToken()) == null) {
      _scheduleRetry();
      return;
    }
    final token = await messaging.getToken();
    if (!_isCurrent(epoch)) return;
    if (token == null || token.trim().isEmpty) {
      _scheduleRetry();
      return;
    }
    final binding = (user: session.userId, token: token);
    if (_synced == binding) return;
    // Write ownership before the request, since a lost HTTP response can still
    // mean the server accepted the token.
    if (!await _preferences.setString(_ownerKey, session.userId)) {
      throw StateError('Could not persist notification ownership');
    }
    if (!_isCurrent(epoch)) return;
    final cancellation = _pendingRequest = CancelToken();
    try {
      await _tokens.save(token, session.credential, cancellation);
      if (_isCurrent(epoch)) {
        _synced = binding;
        _deliverLaunchTap();
      }
    } finally {
      if (_pendingRequest == cancellation) _pendingRequest = null;
    }
  }

  Future<void> _clearDelivered() async {
    try { await _local.cancelAll(); } catch (_) {}
  }

  bool _remember(Set<String> set, String? id) {
    if (id == null || id.isEmpty) return true;
    if (!set.add(id)) return false;
    if (set.length > 128) set.remove(set.first);
    return true;
  }

  Future<void> _show(RemoteMessage message) async {
    final binding = _synced;
    final notice = message.notification;
    if (binding == null || _rotating || notice == null) return;
    final epoch = _epoch;
    final id = ++_notificationId;
    try {
      final session = await _session(epoch);
      if (session?.userId != binding.user || !_isCurrent(epoch) ||
          !_remember(_messages, message.messageId)) return;
      _foregroundUpdates.add(null);
      await _local.show(
        id: id,
        title: notice.title,
        body: notice.body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(_channelId, 'Luqma',
            icon: _icon, importance: Importance.high, priority: Priority.high),
          iOS: DarwinNotificationDetails(),
        ),
        payload: jsonEncode({'owner': binding.user, 'data': message.data, 'id': message.messageId}),
      );
      if (_synced?.user != binding.user || _ending) await _local.cancel(id: id);
    } catch (_) {}
  }

  void _handleRemoteTap(RemoteMessage message) {
    final owner = _synced?.user;
    if (owner != null) {
      _openTap(owner, message.data, message.messageId);
      return;
    }
    final previous = _preferences.getString(_ownerKey);
    if (!_ending && !_rotating && _authenticated && previous != null) {
      _launchTap = (owner: previous, data: message.data, id: message.messageId);
    }
  }

  ({String owner, Map<String, dynamic> data, String? id})? _decodeLocalTap(String? payload) {
    try {
      final decoded = jsonDecode(payload ?? '');
      if (decoded is Map<String, dynamic> && decoded['owner'] is String &&
          decoded['data'] is Map<String, dynamic>) {
        return (owner: decoded['owner'] as String, data: decoded['data'] as Map<String, dynamic>,
          id: decoded['id'] is String ? decoded['id'] as String : null);
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  void _handleLocalTap(String? payload) {
    final tap = _decodeLocalTap(payload);
    if (tap != null) _openTap(tap.owner, tap.data, tap.id);
  }

  void _deliverLaunchTap() {
    final tap = _launchTap;
    final binding = _synced;
    if (tap == null || binding == null) return;
    _launchTap = null;
    _openTap(tap.owner, tap.data, tap.id);
  }

  void _openTap(String owner, Map<String, dynamic> data, String? id) {
    unawaited(_openVerifiedTap(owner, data, id));
  }

  Future<void> _openVerifiedTap(String owner, Map<String, dynamic> data, String? id) async {
    if (_rotating || _synced?.user != owner) return;
    final epoch = _epoch;
    try {
      final session = await _session(epoch);
      if (session?.userId == owner && _isCurrent(epoch) && _remember(_taps, id)) {
        _router.open(data);
      }
    } catch (_) {}
  }

  Future<void> dispose() async {
    _disposed = true;
    _retry?.cancel();
    _pendingRequest?.cancel();
    if (_ready) WidgetsBinding.instance.removeObserver(this);
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _foregroundUpdates.close();
  }
}
