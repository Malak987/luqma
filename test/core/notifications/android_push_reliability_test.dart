import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/error/failures.dart';
import 'package:luqma_app/core/network/dio_client.dart';
import 'package:luqma_app/core/notifications/fcm_token_remote_data_source.dart';
import 'package:luqma_app/core/notifications/notification_destination_resolver.dart';
import 'package:luqma_app/core/notifications/notification_tap_router.dart';
import 'package:luqma_app/core/notifications/push_notification_platform.dart';
import 'package:luqma_app/core/notifications/push_notifications_service.dart';
import 'package:luqma_app/core/storage/secure_storage_service.dart';
import 'package:luqma_app/core/routing/app_routes.dart';
import 'package:luqma_app/features/authentication/presentation/cubit/auth_session_cubit.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:luqma_app/features/orders/domain/customer_order.dart';

const _legacyOwner = '10000000-0000-4000-8000-000000000001';
const _legacyOrderId = '20000000-0000-4000-8000-000000000001';
const _legacyData = {
  'orderId': _legacyOrderId,
  'type': 'backend-test-event',
  'status': '3',
};
const _currentOrder = CustomerOrder(
  id: _legacyOrderId, userId: _legacyOwner, status: 5, items: [],
);

NotificationTapRouter _orderRouter(Future<OrdersPage> Function(int) getMyOrders) =>
    NotificationTapRouter(resolve: NotificationDestinationResolver(
      getMyOrders: getMyOrders,
      getStore: (id) async => throw StateError('Unexpected store lookup'),
      findProduct: (productId, storeId) async => null,
    ).resolve);

void main() {
  _testAndroidWidgets('a hung Firebase startup times out independently',
      (tester) async {
    final setup = await _Setup.create(tester);
    final gate = setup.platform.firebaseGate = Completer<void>();
    final start = setup.service.start();
    await tester.pump(const Duration(seconds: 12));
    await start;
    expect(setup.logs, contains(contains('firebase_initialization_failed')));
    expect(setup.platform.presentationStarted, isFalse);
    expect(setup.upload.calls, isEmpty);
    gate.complete();
    await tester.pump();
    expect(setup.platform.presentationStarted, isFalse);
  });

  _testAndroidWidgets('initialization reports a safe category without the error text', (tester) async {
    final setup = await _Setup.create(tester);
    setup.platform.initializationError = StateError('sensitive initialization detail');
    await setup.service.start();

    expect(setup.logs, contains(contains('firebase_initialization_failed')));
    expect(setup.logs.join(), isNot(contains('sensitive initialization detail')));
    expect(setup.platform.presentationStarted, isFalse);
    expect(setup.upload.calls, isEmpty);
  });

  _testAndroidWidgets('missing Firebase resources have a distinct diagnostic', (tester) async {
    final setup = await _Setup.create(tester);
    setup.platform.initializationError =
        FirebaseException(plugin: 'core', code: 'not-initialized');
    await setup.service.start();

    expect(setup.logs, contains(contains('firebase_configuration_missing')));
    expect(setup.upload.calls, isEmpty);
  });

  _testAndroidWidgets('permission denial never retrieves or uploads a token', (tester) async {
    final setup = await _Setup.create(tester);
    setup.platform.authorization = AuthorizationStatus.denied;
    await setup.signIn('account-a');
    await setup.start();

    expect(setup.platform.permissionRequests, 1);
    expect(setup.platform.tokenReads, 0);
    expect(setup.upload.calls, isEmpty);
    expect(setup.logs, contains(contains('notification_permission_denied')));
    setup.service.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    expect(setup.platform.permissionRequests, 1);
  });

  _testAndroidWidgets('missing token is diagnosed and retries after the first delay', (tester) async {
    final setup = await _Setup.create(tester);
    setup.platform.token = null;
    await setup.signIn('account-a');
    await setup.start();

    expect(setup.logs, contains(contains('token_generation_failed')));
    expect(setup.upload.calls, isEmpty);
    setup.platform.token = 'device-a';
    await tester.pump(const Duration(seconds: 4));
    expect(setup.upload.calls, [(token: 'device-a', credential: 'auth-account-a')]);
  });

  _testAndroidWidgets('first upload failure suppresses unverified pushes and backs off', (tester) async {
    final setup = await _Setup.create(tester);
    setup.upload.failure = const Failure(FailureCode.network, debugMessage: 'sensitive network detail');
    await setup.signIn('account-a');
    await setup.start();
    setup.platform.send('before');
    await tester.pump();

    expect(setup.upload.calls, hasLength(1));
    expect(setup.platform.shown, isEmpty);
    expect(setup.logs, contains(contains('backend_token_sync_network_failed')));
    expect(setup.logs.join(), isNot(contains('sensitive network detail')));
    await tester.pump(const Duration(seconds: 3));
    expect(setup.upload.calls, hasLength(1));
    await tester.pump(const Duration(seconds: 1));
    expect(setup.upload.calls, hasLength(2));
    setup.upload.failure = null;
    await tester.pump(const Duration(seconds: 7));
    expect(setup.upload.calls, hasLength(2));
    await tester.pump(const Duration(seconds: 1));
    setup.platform.send('after');
    await tester.pump();
    expect(setup.upload.calls, hasLength(3));
    expect(setup.platform.shown, hasLength(1));
  });

  _testAndroidWidgets('restored binding shows one local message and one refresh during a sync outage', (tester) async {
    final setup = await _Setup.create(tester, previousOwner: 'account-a');
    await setup.storage.saveAndroidPushBinding('account-a', 'device-a');
    setup.upload.failure = const Failure(FailureCode.network);
    await setup.signIn('account-a');
    var refreshes = 0;
    final subscription = setup.service.foregroundUpdates.listen((_) => refreshes++);
    addTearDown(subscription.cancel);
    await setup.start();

    setup.platform.send('same-message');
    setup.platform.send('same-message');
    await tester.pump();
    expect(setup.platform.shown, hasLength(1));
    expect(refreshes, 1);
    expect(setup.logs, contains(contains('backend_token_sync_network_failed')));
    expect(setup.logs.join(), isNot(contains('device-a')));
  });

  _testAndroidWidgets('login, token refresh and resume upload only new bindings', (tester) async {
    final setup = await _Setup.create(tester);
    await setup.start();
    expect(setup.upload.calls, isEmpty);

    await setup.signIn('account-a');
    expect(setup.upload.calls, hasLength(1));
    setup.platform.changeToken('device-a');
    await tester.pump();
    expect(setup.upload.calls, hasLength(1));

    setup.platform.changeToken('device-b');
    await tester.pump();
    setup.service.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    expect(setup.upload.calls.map((call) => call.token), ['device-a', 'device-b']);
  });

  _testAndroidWidgets('logout revokes presentation, cancels an in-flight save and deletes the token', (tester) async {
    final setup = await _Setup.create(tester);
    await setup.signIn('account-a');
    await setup.start();
    final pending = Completer<void>();
    setup.upload.pending = pending;
    setup.platform.changeToken('device-b');
    await tester.pump();
    final cancellation = setup.upload.cancellation!;

    await setup.auth.logout();
    setup.platform.send('old-account');
    await tester.pump();
    expect(cancellation.isCancelled, isTrue);
    expect(setup.platform.shown, isEmpty);
    pending.complete();
    await tester.pump();

    expect(setup.platform.tokenDeletions, 1);
    expect(await setup.storage.readAndroidPushBinding(), isNull);
    expect(setup.platform.clearCalls, greaterThanOrEqualTo(1));
  });

  _testAndroidWidgets('account switching rotates first and suppresses pushes without a verified recipient', (tester) async {
    final setup = await _Setup.create(tester, previousOwner: 'account-a');
    await setup.storage.saveAndroidPushBinding('account-a', 'device-a');
    await setup.signIn('account-b');
    await setup.start();
    setup.platform.send('old-account-after-switch');
    await tester.pump();

    expect(setup.platform.tokenDeletions, 1);
    expect(setup.upload.calls.single,
      (token: 'rotated-token', credential: 'auth-account-b'));
    expect(setup.platform.shown, isEmpty);
    expect(setup.preferences.getBool('push_android_account_changed'), isTrue);
  });
  _testAndroidWidgets('logout clears ownership and rotates a token after a failed upload',
      (tester) async {
    final setup = await _Setup.create(tester);
    setup.upload.failure = const Failure(FailureCode.network);
    await setup.start();
    await setup.signIn('account-a');

    expect(setup.upload.calls, hasLength(1));
    expect(setup.preferences.getString('push_installation_owner'), 'account-a');
    expect(await setup.storage.readAndroidPushBinding(), isNull);

    await setup.auth.logout();
    await tester.pump();
    expect(setup.platform.tokenDeletions, 1);
    expect(setup.preferences.getString('push_installation_owner'), isNull);
    expect(await setup.storage.readAndroidPushBinding(), isNull);
  });

  _testAndroidWidgets('local foreground notification resolves its target only on tap', (tester) async {
    const owner = '10000000-0000-4000-8000-000000000001';
    const order = '20000000-0000-4000-8000-000000000001';
    final resolved = <NotificationDestination>[];
    final router = NotificationTapRouter(resolve: (destination, owner, isCurrent) async {
      resolved.add(destination);
      return null;
    });
    final routes = <RouteSettings?>[];
    addTearDown(router.attach(routes.add));
    final setup = await _Setup.create(tester, router: router);
    await setup.signIn(owner);
    await setup.start();

    setup.platform.send('foreground', data: const {
      'version': '1',
      'type': 'order_status',
      'recipientUserId': owner,
      'orderId': order,
      'createdAt': '2026-06-20T13:30:00+03:00',
    });
    await tester.pump();
    expect(setup.platform.lastEventTime, DateTime.utc(2026, 6, 20, 10, 30));
    expect(resolved, isEmpty);
    expect(routes, isEmpty);
    expect(setup.platform.lastShownPayload, isNotNull);
    setup.platform.onLocalTap!(setup.platform.lastShownPayload);
    setup.platform.onLocalTap!(setup.platform.lastShownPayload);
    await tester.pump();
    expect(resolved.single.orderId, order);
    expect(routes, hasLength(1));
  });

  _testAndroidWidgets('Android captures an early warm tap during local plugin setup',
      (tester) async {
    final pages = <int>[];
    final router = _orderRouter((page) async {
      pages.add(page);
      return const OrdersPage([_currentOrder], 1, false);
    });
    final setup = await _Setup.create(tester, router: router,
        previousOwner: _legacyOwner);
    await setup.storage.saveAndroidPushBinding(_legacyOwner, 'device-a');
    await setup.signIn(_legacyOwner);
    final routes = <RouteSettings?>[];
    addTearDown(router.attach(routes.add));
    final presentation = Completer<void>();
    setup.platform.presentationGate = presentation;
    final start = setup.service.start();
    await tester.pump();

    expect(setup.platform.presentationStarted, isTrue);
    setup.platform.opened.add(
      const RemoteMessage(messageId: 'early-warm', data: _legacyData),
    );
    await tester.pump();
    expect(routes, isEmpty);
    presentation.complete();
    await start;
    await tester.pump();

    expect(pages, [1]);
    expect(routes.single?.name, AppRoutes.orderDetails);
    expect(routes.single?.arguments, same(_currentOrder));
  });

  for (final legacy in [true, false]) {
    _testAndroidWidgets('cold Android tap waits for auth and shell, not FCM token (legacy=$legacy)',
        (tester) async {
      final pages = <int>[];
      final router = _orderRouter((page) async {
        pages.add(page);
        return const OrdersPage([_currentOrder], 1, false);
      });
      final setup = await _Setup.create(tester, router: router,
          previousOwner: _legacyOwner);
      await setup.storage.saveAndroidPushBinding(_legacyOwner, 'device-a');
      final token = Completer<String?>();
      setup.platform.tokenGate = token;
      final message = RemoteMessage(messageId: 'cold-tap', data: legacy
          ? _legacyData
          : const {
              'version': '1', 'type': 'order_status',
              'recipientUserId': _legacyOwner, 'orderId': _legacyOrderId,
            });
      setup.platform.coldRemote = message;
      await setup.start();
      await setup.service.start();
      expect(setup.platform.initialReads, 1);
      expect(pages, isEmpty);

      await setup.signIn(_legacyOwner);
      expect(pages, isEmpty);
      expect(setup.platform.tokenReads, 1);
      expect(setup.upload.calls, isEmpty);

      final routes = <RouteSettings?>[];
      addTearDown(router.attach(routes.add));
      await tester.pump();
      expect(routes.single?.name, AppRoutes.orderDetails);
      expect(routes.single?.arguments, same(_currentOrder));

      setup.platform.opened.add(message);
      await tester.pump();
      expect(pages, [1]);
      expect(routes, hasLength(1));
      token.complete('device-a');
      await tester.pump();
    });
  }

  for (final path in ['foreground', 'background', 'cold_remote', 'cold_local']) {
    _testAndroidWidgets('legacy $path tap opens current authorized order', (tester) async {
      final pages = <int>[];
      final router = _orderRouter((page) async {
        pages.add(page);
        return const OrdersPage([_currentOrder], 1, false);
      });
      final setup = await _Setup.create(tester, router: router,
          previousOwner: _legacyOwner);
      await setup.storage.saveAndroidPushBinding(_legacyOwner, 'device-a');
      final routes = <RouteSettings?>[];
      const remote = RemoteMessage(messageId: 'legacy', data: _legacyData);
      if (path == 'cold_remote') setup.platform.coldRemote = remote;
      if (path == 'cold_local') {
        setup.platform.coldLocal = jsonEncode({
          'owner': _legacyOwner, 'id': 'legacy', 'data': _legacyData,
        });
      }
      await setup.start();
      expect(pages, isEmpty);
      await setup.signIn(_legacyOwner);
      expect(routes, isEmpty);
      addTearDown(router.attach(routes.add));

      if (path == 'foreground') {
        setup.platform.send('legacy', data: _legacyData);
        await tester.pump();
        expect(setup.platform.shown, hasLength(1));
        expect(routes, isEmpty);
        expect(pages, [1]);
        setup.platform.onLocalTap!(setup.platform.lastShownPayload);
        setup.platform.onLocalTap!(setup.platform.lastShownPayload);
      } else if (path == 'background') {
        setup.platform.opened.add(remote);
      }
      await tester.pump();

      expect(routes.single?.name, AppRoutes.orderDetails);
      expect(routes.single?.arguments, same(_currentOrder));
      expect(pages, path == 'foreground' ? [1, 1] : [1]);
    });
  }

  _testAndroidWidgets('unverified legacy order text is withheld in the foreground',
      (tester) async {
    final pages = <int>[];
    final router = _orderRouter((page) async {
      pages.add(page);
      return const OrdersPage([], 1, false);
    });
    final routes = <RouteSettings?>[];
    addTearDown(router.attach(routes.add));
    final setup = await _Setup.create(tester, router: router);
    await setup.signIn(_legacyOwner);
    await setup.start();

    setup.platform.send('unknown-legacy-order', data: _legacyData);
    await tester.pump();
    expect(setup.platform.shown, isEmpty);
    expect(routes, isEmpty);
    expect(pages, [1]);
  });

  _testAndroidWidgets('account switch discards a pending legacy lookup',
      (tester) async {
    final lookup = Completer<OrdersPage>();
    final pages = <int>[];
    final router = _orderRouter((page) {
      pages.add(page);
      return lookup.future;
    });
    final routes = <RouteSettings?>[];
    addTearDown(router.attach(routes.add));
    final setup = await _Setup.create(tester, router: router);
    await setup.signIn(_legacyOwner);
    await setup.start();

    setup.platform.opened.add(
      const RemoteMessage(messageId: 'old-legacy', data: _legacyData),
    );
    await tester.pump();
    expect(pages, [1]);
    await setup.auth.logout();
    await tester.pump();
    await setup.signIn('10000000-0000-4000-8000-000000000002');

    lookup.complete(const OrdersPage([_currentOrder], 1, false));
    await tester.pump();
    expect(routes, isEmpty);
  });

  _testAndroidWidgets('Android background tap opens using a trusted binding during an upload failure',
      (tester) async {
    final router = NotificationTapRouter();
    final routes = <RouteSettings?>[];
    addTearDown(router.attach(routes.add));
    final setup = await _Setup.create(tester, router: router, previousOwner: 'account-a');
    await setup.storage.saveAndroidPushBinding('account-a', 'device-a');
    setup.upload.failure = const Failure(FailureCode.network);
    await setup.signIn('account-a');
    await setup.start();
    setup.platform.opened.add(const RemoteMessage(messageId: 'background'));
    await tester.pump();

    expect(setup.upload.calls, hasLength(1));
    expect(routes, [null]);
  });

  for (final local in [false, true]) {
    _testAndroidWidgets('cold ${local ? 'local' : 'remote'} tap waits for session and shell',
        (tester) async {
      final router = NotificationTapRouter();
      final setup = await _Setup.create(tester, router: router, previousOwner: 'account-a');
      await setup.storage.saveAndroidPushBinding('account-a', 'device-a');
      setup.upload.failure = const Failure(FailureCode.network);
      if (local) {
        setup.platform.coldLocal = jsonEncode({'owner': 'account-a', 'data': {}, 'id': 'cold'});
      } else {
        setup.platform.coldRemote = const RemoteMessage(messageId: 'cold');
      }
      await setup.start();
      expect(setup.upload.calls, isEmpty);

      await setup.signIn('account-a');
      final routes = <RouteSettings?>[];
      addTearDown(router.attach(routes.add));
      await tester.pump();
      expect(routes, [null]);
    });
  }

  _testAndroidWidgets('a previous account local tap cannot open the new account shell', (tester) async {
    final router = NotificationTapRouter();
    final setup = await _Setup.create(tester, router: router, previousOwner: 'account-a');
    await setup.signIn('account-a');
    await setup.start();
    setup.platform.send('old');
    await tester.pump();
    final oldPayload = setup.platform.lastShownPayload;
    await setup.auth.logout();
    await tester.pump();
    await setup.signIn('account-b');

    final routes = <RouteSettings?>[];
    addTearDown(router.attach(routes.add));
    setup.platform.onLocalTap!(oldPayload);
    await tester.pump();
    expect(routes, isEmpty);
  });

}

final _fixtures = Expando<_Setup>();

void _testAndroidWidgets(
  String description,
  Future<void> Function(WidgetTester) body,
) {
  testWidgets(description, (tester) async {
    final originalPrint = debugPrint;
    final originalPlatform = debugDefaultTargetPlatformOverride;
    try {
      await body(tester);
    } finally {
      try {
        // Dispose before the widget binding checks timers and debug overrides.
        final fixture = _fixtures[tester];
        if (fixture != null) await tester.runAsync(fixture.dispose);
      } finally {
        _fixtures[tester] = null;
        debugPrint = originalPrint;
        debugDefaultTargetPlatformOverride = originalPlatform;
      }
    }
  });
}

class _Setup {
  _Setup(this.auth, this.storage, this.platform, this.upload, this.preferences,
      this.service, this.logs, this.tester);

  final AuthSessionCubit auth;
  final _Storage storage;
  final _Platform platform;
  final _Upload upload;
  final SharedPreferences preferences;
  final PushNotificationsService service;
  final List<String> logs;
  final WidgetTester tester;

  static Future<_Setup> create(WidgetTester tester, {
    String? previousOwner,
    NotificationTapRouter? router,
  }) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final logs = <String>[];
    debugPrint = (message, {wrapWidth}) {
      if (message != null) logs.add(message);
    };
    SharedPreferences.setMockInitialValues({
      if (previousOwner != null) 'push_installation_owner': previousOwner,
    });
    final preferences = await SharedPreferences.getInstance();
    final storage = _Storage();
    final platform = _Platform();
    final upload = _Upload(storage);
    late final PushNotificationsService service;
    final auth = AuthSessionCubit(secureStorageService: storage,
      onSessionEnding: () => service.sessionEnding());
    service = PushNotificationsService(auth: auth, storage: storage,
      preferences: preferences, tokens: upload, router: router ?? NotificationTapRouter(),
      platform: platform);
    final fixture =
        _Setup(auth, storage, platform, upload, preferences, service, logs, tester);
    _fixtures[tester] = fixture;
    return fixture;
  }

  Future<void> dispose() async {
    await service.dispose();
    await auth.close();
    await platform.dispose();
  }

  Future<void> signIn(String account) async {
    storage.account = account;
    await auth.checkSession();
    await tester.pump();
  }

  Future<void> start() async {
    await service.start();
    await tester.pump();
  }
}

class _Storage extends SecureStorageService {
  _Storage() : super(const FlutterSecureStorage());
  String? account;
  ({String user, String token})? binding;

  @override
  Future<String?> getUserId() async => account;
  @override
  Future<String?> getToken() async => account == null ? null : 'auth-$account';
  @override
  Future<String?> getExpiresAt() async => '2100-01-01T00:00:00Z';
  @override
  Future<void> clearAuthData() async { account = null; }
  @override
  Future<({String user, String token})?> readAndroidPushBinding() async => binding;
  @override
  Future<void> saveAndroidPushBinding(String user, String token) async {
    binding = (user: user, token: token);
  }
  @override
  Future<void> clearAndroidPushBinding() async { binding = null; }
}

class _Upload extends FcmTokenRemoteDataSource {
  _Upload(_Storage storage) : super(DioClient(storage, dio: Dio()));
  final calls = <({String token, String credential})>[];
  Failure? failure;
  Completer<void>? pending;
  CancelToken? cancellation;

  @override
  Future<void> save(String token, String sessionToken, CancelToken cancellation) async {
    calls.add((token: token, credential: sessionToken));
    this.cancellation = cancellation;
    if (failure case final failure?) throw FailureException(failure);
    await pending?.future;
  }
}

class _Platform extends PushNotificationPlatform {
  final _tokens = StreamController<String>.broadcast();
  final _messages = StreamController<RemoteMessage>.broadcast();
  final opened = StreamController<RemoteMessage>.broadcast();
  String? lastShownPayload;
  void Function(String?)? onLocalTap;
  RemoteMessage? coldRemote;
  String? coldLocal;
  Completer<void>? presentationGate;
  Completer<String?>? tokenGate;
  int initialReads = 0;
  final shown = <int>[];
  Object? initializationError;
  Completer<void>? firebaseGate;
  DateTime? lastEventTime;
  bool presentationStarted = false;
  AuthorizationStatus authorization = AuthorizationStatus.authorized;
  String? token = 'device-a';
  int permissionRequests = 0;
  int tokenReads = 0;
  int tokenDeletions = 0;
  int clearCalls = 0;

  @override
  Future<PushProject> initializeFirebase() async {
    if (initializationError case final failure?) throw failure;
    await firebaseGate?.future;
    return (projectId: 'luqma-c3766', messagingSenderId: '587240620921');
  }
  @override
  Future<void> initializePresentation({
    required Future<void> Function(RemoteMessage) onBackground,
    required void Function(String?) onLocalTap,
    required bool ios,
  }) async {
    presentationStarted = true;
    this.onLocalTap = onLocalTap;
    await presentationGate?.future;
  }
  @override
  Stream<String> get tokenChanges => _tokens.stream;
  @override
  Stream<RemoteMessage> get messages => _messages.stream;
  @override
  Stream<RemoteMessage> get openedMessages => opened.stream;
  @override
  Future<RemoteMessage?> initialMessage() async {
    initialReads++;
    return coldRemote;
  }
  @override
  Future<String?> localLaunchPayload() async => coldLocal;
  @override
  Future<AuthorizationStatus> permission() async => authorization;
  @override
  Future<AuthorizationStatus> requestPermission() async {
    permissionRequests++;
    return authorization;
  }
  @override
  Future<void> setAutoInitEnabled(bool value) async {}
  @override
  Future<String?> getToken() async {
    tokenReads++;
    final pending = tokenGate;
    return pending == null ? token : await pending.future;
  }
  @override
  Future<void> deleteToken() async {
    tokenDeletions++;
    token = 'rotated-token';
  }
  @override
  Future<void> show(int id, RemoteNotification notice, String payload,
      {DateTime? eventTime}) async {
    lastShownPayload = payload;
    lastEventTime = eventTime;
    shown.add(id);
  }
  @override
  Future<void> cancel(int id) async { shown.remove(id); }
  @override
  Future<void> cancelAll() async {
    clearCalls++;
    shown.clear();
  }

  void send(String id, {Map<String, dynamic> data = const {}}) =>
      _messages.add(RemoteMessage(
        messageId: id, data: data, notification: const RemoteNotification(title: 'Test'),
      ));
  void changeToken(String value) {
    token = value;
    _tokens.add(value);
  }
  Future<void> dispose() async {
    await _tokens.close();
    await _messages.close();
    await opened.close();
  }
}
