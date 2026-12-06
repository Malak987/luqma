import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/network/api_constants.dart';
import 'package:luqma_app/core/network/dio_client.dart';
import 'package:luqma_app/core/network/retry_interceptor.dart';
import 'package:luqma_app/core/storage/secure_storage_service.dart';
import 'package:luqma_app/features/account/data/repositories/account_deletion_repository_impl.dart';
import 'package:luqma_app/features/authentication/presentation/cubit/auth_session_cubit.dart';
import 'package:luqma_app/features/authentication/presentation/cubit/auth_session_state.dart';

class _Storage extends SecureStorageService {
  _Storage() : super(const FlutterSecureStorage());

  String? token = 'test-session';

  @override
  Future<String?> getToken() async => token;

  @override
  Future<String?> getExpiresAt() async =>
      DateTime.now().add(const Duration(hours: 1)).toIso8601String();

  @override
  Future<void> clearAuthData() async {
    token = null;
  }
}

void main() {
  late _Storage storage;
  late AuthSessionCubit session;
  late List<RequestOptions> calls;
  late bool succeeded;
  late int cleared;

  setUp(() async {
    storage = _Storage();
    calls = [];
    succeeded = true;
    cleared = 0;
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
    addTearDown(() => dio.close(force: true));
    final client = DioClient(storage, dio: dio);
    dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      calls.add(request);
      handler.resolve(Response<Object?>(
        requestOptions: request,
        statusCode: 200,
        data: succeeded ? null : {'isSucceeded': false},
      ));
    }));
    session = AuthSessionCubit(
      secureStorageService: storage,
      accountDeletion: AccountDeletionRepositoryImpl(client),
      onSessionCleared: () async { cleared++; },
    );
    addTearDown(session.close);
    await session.checkSession();
  });

  test('confirmed deletion sends one authenticated DELETE and clears session', () async {
    await session.deleteAccount(confirm: () async => true);
    final request = calls.single;
    expect(request.method, 'DELETE');
    expect(request.path, ApiConstants.deleteAccount);
    expect(request.data, isNull);
    expect(request.headers['Authorization'], 'Bearer test-session');
    expect(request.extra[RetryInterceptor.disableKey], isTrue);
    expect(storage.token, isNull);
    expect(cleared, 1);
    expect(session.state.status, AuthSessionStatus.unauthenticated);
  });

  test('cancel or session change sends no deletion request', () async {
    await session.deleteAccount(confirm: () async => false);
    await session.deleteAccount(confirm: () async {
      storage.token = 'another-test-session';
      return true;
    });
    expect(calls, isEmpty);
    expect(cleared, 0);
  });

  test('rejected deletion preserves the active session', () async {
    succeeded = false;
    await expectLater(session.deleteAccount(confirm: () async => true), throwsException);
    expect(calls, hasLength(1));
    expect(storage.token, 'test-session');
    expect(cleared, 0);
    expect(session.state.status, AuthSessionStatus.authenticated);
  });
}
