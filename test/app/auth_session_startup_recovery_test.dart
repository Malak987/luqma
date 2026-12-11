import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/storage/secure_storage_service.dart';
import 'package:luqma_app/features/authentication/presentation/cubit/auth_session_cubit.dart';
import 'package:luqma_app/features/authentication/presentation/cubit/auth_session_state.dart';

void main() {
  testWidgets('a hung credential read can retry without clearing the session',
      (tester) async {
    final storage = _Storage();
    final session = AuthSessionCubit(secureStorageService: storage);
    final check = session.checkSession();
    await tester.pump(const Duration(seconds: 6));
    await check;
    expect(session.state.status, AuthSessionStatus.unavailable);
    expect(storage.clears, 0);

    storage.hang = false;
    await session.checkSession();
    expect(session.state.status, AuthSessionStatus.authenticated);
    storage.old.complete(null);
    await tester.pump();
    expect(session.state.status, AuthSessionStatus.authenticated);
    expect(storage.clears, 0);
    await session.close();
  });

  testWidgets('a confirmed expired credential is cleared', (tester) async {
    final storage = _Storage()
      ..hang = false
      ..expired = true;
    final session = AuthSessionCubit(secureStorageService: storage);
    await session.checkSession();
    expect(session.state.status, AuthSessionStatus.unauthenticated);
    expect(storage.clears, 1);
    await session.close();
  });
}

class _Storage extends SecureStorageService {
  _Storage() : super(const FlutterSecureStorage());

  final old = Completer<String?>();
  bool hang = true;
  bool expired = false;
  int clears = 0;

  @override
  Future<String?> getToken() => hang ? old.future : Future.value('test-token');
  @override
  Future<String?> getExpiresAt() async => DateTime.now()
      .toUtc()
      .add(Duration(days: expired ? -1 : 1))
      .toIso8601String();
  @override
  Future<void> clearAuthData() async => clears++;
}
