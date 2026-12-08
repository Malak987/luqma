import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/error/failures.dart';
import 'package:luqma_app/features/authentication/login/domain/entities/auth_session.dart';
import 'package:luqma_app/features/authentication/login/domain/repositories/login_repository.dart';
import 'package:luqma_app/features/authentication/login/domain/usecases/login_use_case.dart';

class _LoginRepository implements LoginRepository {
  final response = Completer<AuthSession>();
  int requests = 0;

  @override
  Future<AuthSession> login({required String email, required String password}) {
    requests++;
    return response.future;
  }
}

void main() {
  test('different callers share one in-flight sign-in guard', () async {
    final repo = _LoginRepository();
    final login = LoginUseCase(repo);
    final signingIn = login(email: 'first@example.test', password: 'fake');
    await expectLater(login(email: 'second@example.test', password: 'fake'),
        throwsA(isA<FailureException>()));
    expect(repo.requests, 1);
    final session = AuthSession(
        userId: 'first',
        userName: '',
        role: 'User',
        token: 'fake',
        expiresAt: DateTime.utc(2100));
    repo.response.complete(session);
    expect(await signingIn, session);
    await login(email: 'second@example.test', password: 'fake');
    expect(repo.requests, 2);
  });
}
