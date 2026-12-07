import '../../../shared/domain/verification_resend_limiter.dart';
import '../entities/register_result.dart';
import '../repositories/register_repository.dart';

/// Application-level Register operation.
///
/// Knows nothing about Dio, Flutter widgets, GetIt or storage; it only
/// forwards to the repository abstraction.
class RegisterUseCase {
  const RegisterUseCase(this._repository,
      {VerificationResendLimiter? resendLimiter})
      : _resendLimiter = resendLimiter;

  final RegisterRepository _repository;
  final VerificationResendLimiter? _resendLimiter;

  Future<RegisterResult> call({
    required String userName,
    required String email,
    required String password,
    required String confirmPassword,
    required String phoneNumber,
    required String address,
  }) async {
    final result = await _repository.register(
      userName: userName,
      email: email,
      password: password,
      confirmPassword: confirmPassword,
      phoneNumber: phoneNumber,
      address: address,
    );
    await _resendLimiter?.begin(VerificationOperation.emailVerification, email);
    return result;
  }
}
