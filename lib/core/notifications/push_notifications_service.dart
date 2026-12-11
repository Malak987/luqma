import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/authentication/presentation/cubit/auth_session_cubit.dart';
import '../../features/authentication/presentation/cubit/auth_session_state.dart';
import '../error/failures.dart';
import '../storage/secure_storage_service.dart';
import 'fcm_token_remote_data_source.dart';
import 'notification_tap_router.dart';
import 'notification_error_log.dart';
import 'notification_destination_resolver.dart';
import 'push_notification_platform.dart';
import 'notification_time.dart';

/// Notification messages are displayed by the OS in the background. Data-only
/// messages need a verified payload/audience contract before they are displayed.
@pragma('vm:entry-point')
Future<void> luqmaBackgroundMessage(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) await Firebase.initializeApp();
  } catch (_) {
    reportAndroidFcmError(AndroidFcmError.backgroundFirebaseInitializationFailed);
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
    PushNotificationPlatform? platform,
  }) : _auth = auth, _storage = storage, _preferences = preferences,
       _tokens = tokens, _router = router,
       _platform = platform ?? PushNotificationPlatform();

  static const _ownerKey = 'push_installation_owner';
  static const _rotateKey = 'push_rotation_pending';
  static const _askedKey = 'push_permission_requested';
  static const _firstAndroidOwnerKey = 'push_android_first_owner';
  static const _androidAccountChangedKey = 'push_android_account_changed';

  final AuthSessionCubit _auth;
  final SecureStorageService _storage;
  final SharedPreferences _preferences;
  final FcmTokenRemoteDataSource _tokens;
  final NotificationTapRouter _router;
  final PushNotificationPlatform _platform;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  final _messages = <String>{};
  final _taps = <String>{};
  final _foregroundUpdates = StreamController<void>.broadcast();
  Stream<void> get foregroundUpdates => _foregroundUpdates.stream;

  // A successful binding can be used for presentation while a repeated PUT
  // is in flight or unavailable. It never authorizes a new token or account.
  ({String user, String token})? _androidForegroundBinding;
  // A persisted, acknowledged account binding can authorize a tap while
  // Firebase is still reading the current token. Foreground presentation
  // still requires the exact current token binding above.
  String? _androidTapOwner;
  ({String user, String token})? _synced;
  ({String owner, Map<String, dynamic> data, String? id})? _launchTap;
  CancelToken? _pendingRequest;
  Timer? _retry;
  int _attempt = 0;
  int _epoch = 0;
  int _accountEpoch = 0;
  int _androidTokenEpoch = 0;
  int _notificationId = 0;
  bool _started = false;
  bool _ending = false;
  bool _disposed = false;
  bool _ready = false;
  bool _rotating = false;
  bool _running = false;
  bool _queued = false;
  bool _enabledForSession = false;

  bool get _android => defaultTargetPlatform == TargetPlatform.android;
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
      final project = await _platform.initializeFirebase().timeout(const Duration(seconds: 12));
      if (_disposed) return;
      if (project.projectId != 'luqma-c3766' ||
          project.messagingSenderId != '587240620921') {
        reportAndroidFcmError(AndroidFcmError.firebaseProjectMismatch);
        return;
      }
      // Register before the local plugin's async setup. A warm tap can
      // arrive as soon as FlutterFire initializes its Dart channel.
      if (_android) {
        _subscriptions.add(_platform.openedMessages.listen(_handleRemoteTap));
      }
      final androidInitial = _android ? _readAndroidInitialMessage() : null;
      await _platform.initializePresentation(
        onBackground: luqmaBackgroundMessage,
        onLocalTap: _handleLocalTap,
        ios: _iOS,
      );
      if (_disposed) return;
      _subscriptions.addAll([
        _auth.stream.listen((state) {
          if (state.status == AuthSessionStatus.authenticated) _ending = false;
          _invalidateSession();
          _schedule();
        }),
        _platform.tokenChanges.listen((_) {
          if (_android) _androidTokenEpoch++;
          _androidForegroundBinding = null;
          _schedule();
        }, onError: (_) => reportAndroidFcmError(AndroidFcmError.tokenRefreshFailed)),
        _platform.messages.listen((message) => unawaited(_show(message))),
        if (!_android) _platform.openedMessages.listen(_handleRemoteTap),
      ]);
      WidgetsBinding.instance.addObserver(this);
      _ready = true;
      _schedule();
      final initial = await (androidInitial ?? _platform.initialMessage());
      if (_disposed || bootEpoch != _accountEpoch || bootOwner == null ||
          _rotating || _preferences.getBool(_rotateKey) == true) {
        return;
      }
      if (initial != null) {
        _launchTap ??= (owner: bootOwner, data: initial.data, id: initial.messageId);
      } else {
        final payload = await _platform.localLaunchPayload();
        if (_disposed || bootEpoch != _accountEpoch || _rotating) {
          return;
        }
        if (payload != null) _launchTap ??= _decodeLocalTap(payload);
      }
      _deliverLaunchTap();
    } catch (error) {
      final missingConfig = error is FirebaseException &&
          error.plugin == 'core' &&
          (error.code == 'not-initialized' ||
              (error.message?.contains('Failed to load FirebaseOptions from resource') ?? false));
      reportAndroidFcmError(_ready
          ? AndroidFcmError.notificationLaunchReadFailed
          : missingConfig
              ? AndroidFcmError.firebaseConfigurationMissing
              : AndroidFcmError.firebaseInitializationFailed);
    }
  }

  Future<RemoteMessage?> _readAndroidInitialMessage() async {
    try {
      return await _platform.initialMessage();
    } catch (_) {
      reportAndroidFcmError(AndroidFcmError.remoteColdLaunchReadFailed);
      return null;
    }
  }

  /// Called synchronously before credentials are cleared. It never blocks logout.
  void sessionEnding() {
    _ending = true;
    _accountEpoch++;
    final hasOwner = _preferences.getString(_ownerKey) != null;
    _invalidateSession();
    _launchTap = null;
    if (_android) _router.clear();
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
    _androidForegroundBinding = null;
    _androidTapOwner = null;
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
          reportAndroidFcmError(AndroidFcmError.notificationSyncStepFailed);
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

  Future<void> _rememberAndroidOwner(String? previous, String? current) async {
    if (!_android) return;
    final first = _preferences.getString(_firstAndroidOwnerKey) ?? previous ?? current;
    if (first == null) return;
    if (_preferences.getString(_firstAndroidOwnerKey) == null &&
        !await _preferences.setString(_firstAndroidOwnerKey, first)) {
      throw StateError('Could not persist Android notification account history');
    }
    if ((previous != null && previous != first || current != null && current != first) &&
        _preferences.getBool(_androidAccountChangedKey) != true &&
        !await _preferences.setBool(_androidAccountChangedKey, true)) {
      throw StateError('Could not persist Android notification account switch');
    }
  }

  Future<void> _sync() async {
    final epoch = _epoch;
    final session = await _session(epoch);
    final owner = _preferences.getString(_ownerKey);
    if (owner != null) await _rememberAndroidOwner(owner, session?.userId);
    final mustRotate = _rotating || _preferences.getBool(_rotateKey) == true ||
        (owner != null && (session != null && session.userId != owner ||
          _auth.state.status == AuthSessionStatus.unauthenticated));
    if (mustRotate) {
      _rotating = true;
      _synced = null;
      _androidForegroundBinding = null;
      _androidTapOwner = null;
      _launchTap = null;
      if (_android) _router.clear();
      await _markRotation();
      if (_android) await _storage.clearAndroidPushBinding();
      await _platform.setAutoInitEnabled(false);
      _enabledForSession = false;
      await _clearDelivered();
      await _platform.deleteToken();
      await _preferences.remove(_ownerKey);
      await _preferences.remove(_rotateKey);
      _rotating = false;
    }
    if (session == null || !_isCurrent(epoch)) return;
    if (_android) {
      await _restoreAndroidTapOwner(session.userId, epoch);
    }
    if (!_isCurrent(epoch) || !_foreground) return;

    var permission = await _platform.permission();
    if (!_isCurrent(epoch)) return;
    final canAsk = _iOS ? permission == AuthorizationStatus.notDetermined
        : permission == AuthorizationStatus.denied ||
          permission == AuthorizationStatus.notDetermined;
    if (canAsk && _preferences.getBool(_askedKey) != true) {
      permission = await _platform.requestPermission();
      await _preferences.setBool(_askedKey, true);
    }
    if (!_isCurrent(epoch)) return;
    if (permission != AuthorizationStatus.authorized &&
        permission != AuthorizationStatus.provisional) {
      _androidForegroundBinding = null;
      reportAndroidFcmError(AndroidFcmError.notificationPermissionDenied);
      return;
    }

    if (!_enabledForSession) {
      _enabledForSession = true;
      try {
        await _platform.setAutoInitEnabled(true);
      } catch (_) {
        _enabledForSession = false;
        rethrow;
      }
    }
    if (!_isCurrent(epoch)) return;
    if (_iOS && (await _platform.getApnsToken()) == null) {
      _scheduleRetry();
      return;
    }
    final tokenEpoch = _androidTokenEpoch;
    final String? token;
    try {
      token = await _platform.getToken();
    } catch (_) {
      if (_isCurrent(epoch)) {
        _androidForegroundBinding = null;
        reportAndroidFcmError(AndroidFcmError.tokenGenerationFailed);
        _scheduleRetry();
      }
      return;
    }
    if (!_isCurrent(epoch) || tokenEpoch != _androidTokenEpoch) return;
    if (token == null || token.trim().isEmpty) {
      _androidForegroundBinding = null;
      reportAndroidFcmError(AndroidFcmError.tokenGenerationFailed);
      _scheduleRetry();
      return;
    }
    final binding = (user: session.userId, token: token);
    if (_android) {
      if (_androidForegroundBinding != binding && owner == session.userId &&
          !_rotating && _preferences.getBool(_rotateKey) != true) {
        try {
          final stored = await _storage.readAndroidPushBinding();
          if (!_isCurrent(epoch) || tokenEpoch != _androidTokenEpoch) return;
          _androidForegroundBinding = stored == binding ? binding : null;
        } catch (_) {
          reportAndroidFcmError(AndroidFcmError.notificationBindingReadFailed);
        }
      }
      if (!_isCurrent(epoch)) return;
      if (_androidForegroundBinding != binding) _androidForegroundBinding = null;
    }
    if (_android && _androidForegroundBinding == binding) _deliverLaunchTap();
    if (_synced == binding) {
      if (_android && tokenEpoch == _androidTokenEpoch) _androidForegroundBinding = binding;
      return;
    }
    await _rememberAndroidOwner(owner, session.userId);
    if (!_isCurrent(epoch) || tokenEpoch != _androidTokenEpoch) return;
    // Write ownership before the request, since a lost HTTP response can still
    // mean the server accepted the token.
    if (!await _preferences.setString(_ownerKey, session.userId)) {
      throw StateError('Could not persist notification ownership');
    }
    if (!_isCurrent(epoch) || tokenEpoch != _androidTokenEpoch) return;
    final cancellation = _pendingRequest = CancelToken();
    try {
      await _tokens.save(token, session.credential, cancellation);
      if (_isCurrent(epoch)) {
        _synced = binding;
        if (_android && tokenEpoch == _androidTokenEpoch) {
          _androidForegroundBinding = binding;
          _androidTapOwner = binding.user;
          try {
            await _storage.saveAndroidPushBinding(binding.user, binding.token);
          } catch (_) {
            reportAndroidFcmError(AndroidFcmError.notificationBindingWriteFailed);
          }
        }
        if (_isCurrent(epoch)) _deliverLaunchTap();
      }
    } on FailureException catch (error) {
      if (_isCurrent(epoch)) {
        reportAndroidFcmError(switch (error.failure.code) {
          FailureCode.network => AndroidFcmError.backendTokenSyncNetworkFailed,
          FailureCode.invalidCredentials => AndroidFcmError.backendTokenSyncAuthFailed,
          FailureCode.validation => AndroidFcmError.backendTokenSyncRejected,
          _ => AndroidFcmError.backendTokenSyncFailed,
        });
        if (_android && error.failure.code == FailureCode.invalidCredentials) {
          _androidForegroundBinding = null;
          _androidTapOwner = null;
          try {
            await _storage.clearAndroidPushBinding();
          } catch (_) {
            reportAndroidFcmError(AndroidFcmError.notificationBindingClearFailed);
          }
        }
        rethrow;
      }
    } finally {
      if (_pendingRequest == cancellation) _pendingRequest = null;
    }
  }

  Future<void> _restoreAndroidTapOwner(String owner, int epoch) async {
    bool isCurrent() => _isCurrent(epoch) && !_rotating &&
        _preferences.getBool(_rotateKey) != true &&
        _preferences.getString(_ownerKey) == owner;
    if (!isCurrent() || _androidTapOwner == owner) return;
    try {
      final binding = await _storage.readAndroidPushBinding();
      if (!isCurrent() || binding == null || binding.user != owner ||
          binding.token.isEmpty) return;
      _androidTapOwner = owner;
      _deliverLaunchTap();
    } catch (_) {
      reportAndroidFcmError(AndroidFcmError.notificationTapBindingReadFailed);
    }
  }

  Future<void> _clearDelivered() async {
    try { await _platform.cancelAll(); } catch (_) {}
  }

  bool _remember(Set<String> set, String? id) {
    if (id == null || id.isEmpty) return true;
    if (!set.add(id)) return false;
    if (set.length > 128) set.remove(set.first);
    return true;
  }

  Future<void> _show(RemoteMessage message) async {
    final binding = _android ? _androidForegroundBinding : _synced;
    final notice = message.notification;
    if (binding == null || _rotating || notice == null) {
      return;
    }
    final epoch = _epoch;
    final id = ++_notificationId;
    try {
      final session = await _session(epoch);
      if (session?.userId != binding.user || !_isCurrent(epoch) ||
          (_android && (_androidForegroundBinding != binding ||
              _preferences.getString(_ownerKey) != binding.user ||
              _preferences.getBool(_rotateKey) == true))) {
        return;
      }
      if (!_remember(_messages, message.messageId)) {
        return;
      }
      NotificationDestination? destination;
      if (_android) {
        destination = parseNotificationDestination(message.data, binding.user);
        if (destination == null) return;
      }
      _foregroundUpdates.add(null);
      if (destination != null && destination.isLegacyOrder) {
        // Verify ownership before presenting text without a recipient UUID.
        // This lookup never queues navigation. The tap does a fresh lookup.
        bool isCurrent() => _isCurrent(epoch) && !_rotating &&
            _androidForegroundBinding == binding &&
            _preferences.getString(_ownerKey) == binding.user &&
            _preferences.getBool(_rotateKey) != true;
        final mayPresent =
            await _router.canPresentLegacyOrder(destination, binding.user, isCurrent);
        if (!mayPresent || await _session(epoch) != session || !isCurrent()) {
          return;
        }
      } else if (_android && (isUnversionedOrderNotification(message.data) ||
          _preferences.getString(_firstAndroidOwnerKey) != binding.user ||
          _preferences.getBool(_androidAccountChangedKey) == true)) {
        return;
      }
      final payload = jsonEncode(
        {'owner': binding.user, 'data': message.data, 'id': message.messageId},
      );
      await _platform.show(id, notice, payload,
          eventTime: notificationEventTime(
            createdAt: message.data['createdAt'],
            sentTime: message.sentTime,
            receivedAt: DateTime.now(),
          ));
      if (_android
          ? !_isCurrent(epoch) || _rotating || _androidForegroundBinding != binding
          : _synced?.user != binding.user || _ending) {
        await _platform.cancel(id);
      }
    } catch (_) {
      reportAndroidFcmError(AndroidFcmError.foregroundPresentationFailed);
    }
  }

  void _handleRemoteTap(RemoteMessage message) {
    if (!_android || _ending || _rotating || _preferences.getBool(_rotateKey) == true) {
      return;
    }
    final owner = _preferences.getString(_ownerKey);
    if (owner == null) {
      return;
    }
    _launchTap = (owner: owner, data: message.data, id: message.messageId);
    _deliverLaunchTap();
  }

  ({String owner, Map<String, dynamic> data, String? id})? _decodeLocalTap(String? payload) {
    try {
      final decoded = jsonDecode(payload ?? '');
      if (decoded is Map<String, dynamic> && decoded['owner'] is String &&
          decoded['data'] is Map<String, dynamic>) {
        final data = decoded['data'] as Map<String, dynamic>;
        return (owner: decoded['owner'] as String, data: data,
          id: decoded['id'] is String ? decoded['id'] as String : null);
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  void _handleLocalTap(String? payload) {
    if (!_android || _ending || _rotating || _preferences.getBool(_rotateKey) == true) {
      return;
    }
    final tap = _decodeLocalTap(payload);
    if (tap == null) return;
    if (tap.owner != _preferences.getString(_ownerKey)) {
      return;
    }
    _launchTap = tap;
    _deliverLaunchTap();
  }

  void _deliverLaunchTap() {
    if (!_android || _rotating || _preferences.getBool(_rotateKey) == true) {
      return;
    }
    final tap = _launchTap;
    final trustedOwner = _androidTapOwner ?? _androidForegroundBinding?.user;
    if (tap == null) return;
    if (trustedOwner == null) {
      return;
    }
    _launchTap = null;
    if (tap.owner == trustedOwner) {
      unawaited(_openVerifiedTap(tap.owner, tap.data, tap.id));
    }
  }

  Future<void> _openVerifiedTap(String owner, Map<String, dynamic> data, String? id) async {
    final epoch = _epoch;
    bool isCurrent() => _isCurrent(epoch) && !_rotating &&
        _preferences.getBool(_rotateKey) != true &&
        _preferences.getString(_ownerKey) == owner &&
        (_androidTapOwner ?? _androidForegroundBinding?.user) == owner;
    if (!isCurrent()) {
      return;
    }
    try {
      final session = await _session(epoch);
      if (session?.userId != owner || !isCurrent()) {
        return;
      }
      if (!_remember(_taps, id)) {
        return;
      }
      _router.open(
        data,
        owner: owner,
        isCurrent: isCurrent,
        confirmSession: () async => await _session(epoch) == session,
      );
    } catch (_) {
      reportAndroidFcmError(AndroidFcmError.verifiedTapFailed);
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    if (_android) _router.clear();
    _retry?.cancel();
    _pendingRequest?.cancel();
    if (_ready) WidgetsBinding.instance.removeObserver(this);
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _foregroundUpdates.close();
  }
}
