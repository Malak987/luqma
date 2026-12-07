import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../core/error/failures.dart';
import '../../domain/usecases/forgot_password_use_case.dart';
import '../../domain/usecases/reset_password_use_case.dart';
import 'password_reset_state.dart';
import '../../domain/entities/password_reset_result.dart';
import '../../../shared/domain/verification_resend_limiter.dart';

/// Drives the whole password-reset flow from both screens.
///
/// The production composition root supplies a persisted verification limiter.
class PasswordResetCubit extends Cubit<PasswordResetState> {
  PasswordResetCubit({
    required ForgotPasswordUseCase forgotPasswordUseCase,
    required ResetPasswordUseCase resetPasswordUseCase,
    Duration requestCooldown = defaultRequestCooldown,
    DateTime Function()? now,
    VerificationResendLimiter? resendLimiter,
  })  : _resendLimiter = resendLimiter,
        _forgotPasswordUseCase = forgotPasswordUseCase,
        _resetPasswordUseCase = resetPasswordUseCase,
        _requestCooldown = requestCooldown,
        _now = now ?? DateTime.now,
        super(const PasswordResetState.initial());

  /// Default when a persisted limiter is not supplied.
  static const Duration defaultRequestCooldown = Duration(seconds: 60);

  final ForgotPasswordUseCase _forgotPasswordUseCase;
  final ResetPasswordUseCase _resetPasswordUseCase;
  final Duration _requestCooldown;
  final DateTime Function() _now;

  DateTime? _cooldownEndsAt;
  final VerificationResendLimiter? _resendLimiter;
  static const _operation = VerificationOperation.passwordReset;

  VerificationLimit limitFor(String email) =>
      _resendLimiter?.status(_operation, email) ??
      (seconds: requestCooldownRemaining, remaining: -1, locked: false);

  /// Bumped whenever a session ends.
  ///
  /// A request that was already in flight when the session ended belongs to the
  /// account that has just been signed out. Without this counter its result
  /// would still be written into the state after [clearCachedEmail] had already
  /// wiped that account's address, putting it straight back where the next
  /// account can see it.
  int _sessionGeneration = 0;

  /// Whole seconds remaining before another reset code can be requested.
  /// Starts at zero, because — unlike email verification — no code has been
  /// sent yet when the user first reaches the Forgot screen.
  int get requestCooldownRemaining {
    final endsAt = _cooldownEndsAt;
    if (endsAt == null) {
      return 0;
    }
    final remaining = endsAt.difference(_now()).inMilliseconds;
    if (remaining <= 0) {
      return 0;
    }
    return (remaining / 1000).ceil();
  }

  bool get canRequest => requestCooldownRemaining == 0 && !state.isBusy;

  /// Sends the reset code. Also the mechanism behind the Reset screen's
  /// "resend", which is why [action] distinguishes the two callers.
  Future<void> requestReset({
    required String email,
    PasswordResetAction action = PasswordResetAction.request,
  }) async {
    // Blocked while anything is in flight and during the cooldown, which also
    // guarantees this can never fire automatically.
    final limiter = _resendLimiter;
    if (state.isBusy || isClosed || (limiter == null && !canRequest)) return;
    final limit = limitFor(email);
    if (limiter != null && (limit.locked || limit.seconds > 0)) return;

    final generation = _sessionGeneration;

    emit(
      state.copyWith(
        status: PasswordResetStatus.inFlight,
        pendingAction: action,
        clearFailure: true,
        clearMessage: true,
      ),
    );

    try {
      Future<PasswordResetResult> request() async {
        try {
          return await _forgotPasswordUseCase(email: email);
        } on FailureException catch (error) {
          if (limiter == null ||
              error.failure.code != FailureCode.validation ||
              error.failure.backendCode == 'verification_throttled') rethrow;
          // The API can distinguish unknown accounts. Present the same
          // acknowledgement and next screen for either outcome.
          return const PasswordResetResult(message: '');
        }
      }

      final result = limiter == null
          ? await request()
          : await limiter.send(_operation, email, request);
      if (isClosed || generation != _sessionGeneration) return;
      if (result == null) {
        emit(state.copyWith(
            status: PasswordResetStatus.idle, clearPending: true));
        return;
      }
      if (limiter == null) _cooldownEndsAt = _now().add(_requestCooldown);
      emit(state.copyWith(
        status: PasswordResetStatus.codeSent,
        message: limiter == null ? result.message : null,
        clearMessage: limiter != null,
        lastAction: action,
        email: email.trim(),
        clearFailure: true,
        clearPending: true,
      ));
    } on FailureException catch (error) {
      if (!isClosed && generation == _sessionGeneration) {
        emit(_failureState(error.failure, action));
      }
    } catch (_) {
      if (!isClosed && generation == _sessionGeneration) {
        // Never surface the raw error text.
        emit(
          _failureState(
            const Failure(
              FailureCode.unknown,
              debugMessage: 'Reset code could not be requested',
            ),
            action,
          ),
        );
      }
    }
  }

  Future<void> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    if (state.isBusy) {
      return;
    }

    final generation = _sessionGeneration;

    emit(
      state.copyWith(
        status: PasswordResetStatus.inFlight,
        pendingAction: PasswordResetAction.reset,
        clearFailure: true,
        clearMessage: true,
      ),
    );

    try {
      final result = await _resetPasswordUseCase(
        email: email,
        otp: otp,
        newPassword: newPassword,
      );
      await _resendLimiter?.complete(_operation, email);
      if (!isClosed && generation == _sessionGeneration) {
        emit(
          state.copyWith(
            status: PasswordResetStatus.resetDone,
            message: result.message,
            lastAction: PasswordResetAction.reset,
            clearFailure: true,
            clearPending: true,
          ),
        );
      }
    } on FailureException catch (error) {
      if (!isClosed && generation == _sessionGeneration) {
        emit(_failureState(error.failure, PasswordResetAction.reset));
      }
    } catch (_) {
      if (!isClosed && generation == _sessionGeneration) {
        // Never surface the raw error: it can contain the OTP or password.
        emit(
          _failureState(
            const Failure(
              FailureCode.unknown,
              debugMessage: 'Password could not be reset',
            ),
            PasswordResetAction.reset,
          ),
        );
      }
    }
  }

  /// Convenience wrapper for the Reset screen's resend button. There is no
  /// dedicated backend endpoint, so this deliberately re-requests the code.
  Future<void> resendCode({required String email}) {
    return requestReset(email: email, action: PasswordResetAction.resend);
  }

  /// Clears stale UI state when the Forgot screen is (re)entered, because the
  /// cubit outlives a single visit. The cooldown is intentionally **preserved**
  /// so re-entering the screen cannot be used to bypass it.
  void resetForNewRequest() {
    if (state.isBusy) {
      return;
    }
    emit(
      state.copyWith(
        status: PasswordResetStatus.idle,
        clearFailure: true,
        clearMessage: true,
        clearPending: true,
      ),
    );
  }

  /// Drops the address this cubit cached, for use when a session ends.
  ///
  /// This cubit is a singleton, so the address one account used would otherwise
  /// still be sitting in [PasswordResetState.email] when the next account signs
  /// in on the same device — and the Reset screen falls back to exactly that
  /// field when it is opened without a route argument.
  ///
  /// The cooldown is deliberately left alone, and [requestCooldownRemaining]
  /// keeps reporting it. Resetting it on logout would make the only rate limit
  /// this client has trivially bypassable: logging out and back in costs
  /// nothing, so a caller could cycle accounts to send unlimited reset emails.
  /// The cost of keeping it is bounded — at most 60 seconds, visible as a live
  /// countdown on both reset screens — and it cannot outlive the process.
  void clearCachedEmail() {
    // Discard anything still in flight before wiping the state, so a late
    // result cannot re-write the previous account's address.
    _sessionGeneration++;
    emit(
      state.copyWith(
        status: PasswordResetStatus.idle,
        clearFailure: true,
        clearMessage: true,
        clearPending: true,
        email: '',
      ),
    );
  }

  /// Lets the user dismiss an inline error and try again.
  void clearFailure() {
    if (state.hasFailure) {
      emit(
        state.copyWith(
          status: PasswordResetStatus.idle,
          clearFailure: true,
          clearPending: true,
        ),
      );
    }
  }

  PasswordResetState _failureState(
      Failure failure, PasswordResetAction action) {
    return state.copyWith(
      status: PasswordResetStatus.failure,
      failure: failure,
      failedAction: action,
      clearMessage: true,
      clearPending: true,
    );
  }
}
