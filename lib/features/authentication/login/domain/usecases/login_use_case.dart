import '../../../../../core/error/failures.dart';

import '../entities/auth_session.dart';
import '../repositories/login_repository.dart';

class LoginUseCase {
  LoginUseCase(this._repository);

  final LoginRepository _repository;
  bool _signingIn = false;

  Future<AuthSession> call({
    required String email,
    required String password,
  }) async {
    if (_signingIn) {
      throw const FailureException(Failure(FailureCode.validation));
    }
    _signingIn = true;
    try {
      return await _repository.login(email: email, password: password);
    } finally {
      _signingIn = false;
    }
  }
}
