import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/storage/secure_storage_service.dart';
import '../../../../core/error/failures.dart';
import '../../../account/domain/repositories/account_deletion_repository.dart';
import 'auth_session_state.dart';

class AuthSessionCubit extends Cubit<AuthSessionState> {
  AuthSessionCubit({
    required SecureStorageService secureStorageService,
    Future<void> Function()? onSessionCleared,
    AccountDeletionRepository? accountDeletion,
    void Function()? onSessionEnding,
  })  : _secureStorageService = secureStorageService,
        _onSessionCleared = onSessionCleared,
        _accountDeletion = accountDeletion,
        _onSessionEnding = onSessionEnding,
        super(const AuthSessionState.initial());

  final SecureStorageService _secureStorageService;
  final AccountDeletionRepository? _accountDeletion;
  bool _deleting = false;

  Future<void> deleteAccount({required Future<bool> Function() confirm}) async {
    if (_deleting || isClosed) return;
    final repository = _accountDeletion;
    if (repository == null || state.status != AuthSessionStatus.authenticated) {
      throw const FailureException(Failure(FailureCode.invalidCredentials));
    }
    _deleting = true;
    try {
      final token = await _secureStorageService.getToken();
      if (token == null || token.isEmpty) {
        throw const FailureException(Failure(FailureCode.invalidCredentials));
      }
      if (!await confirm() || isClosed ||
          state.status != AuthSessionStatus.authenticated ||
          await _secureStorageService.getToken() != token) return;
      await repository.deleteCurrentAccount(token);
      // A late response for an old session must not sign out the new account.
      if (!isClosed && await _secureStorageService.getToken() == token) {
        await logout();
      }
    } finally {
      _deleting = false;
    }
  }

  /// Runs whenever stored credentials are removed (logout or expired session),
  /// so per-customer caches such as the address snapshot cannot outlive them.
  final Future<void> Function()? _onSessionCleared;
  final void Function()? _onSessionEnding;

  Future<void> _clearPrivateCaches() async {
    try {
      await _onSessionCleared?.call();
    } catch (_) {}
  }

  Future<void> checkSession() async {
    if (state.status == AuthSessionStatus.checking) {
      return;
    }

    emit(const AuthSessionState.checking());

    try {
      final token = await _secureStorageService.getToken();
      final expiresAt = await _secureStorageService.getExpiresAt();

      if (token == null ||
          token.isEmpty ||
          expiresAt == null ||
          expiresAt.isEmpty) {
        await _clearInvalidSession();
        return;
      }

      final expirationDate = DateTime.tryParse(expiresAt);

      if (expirationDate == null ||
          !expirationDate.isAfter(DateTime.now().toUtc())) {
        await _clearInvalidSession();
        return;
      }

      if (!isClosed) {
        emit(const AuthSessionState.authenticated());
      }
    } catch (_) {
      await _clearInvalidSession();
    }
  }

  Future<void> logout() async {
    try { _onSessionEnding?.call(); } catch (_) {}
    await _secureStorageService.clearAuthData();
    await _clearPrivateCaches();

    if (!isClosed) {
      emit(const AuthSessionState.unauthenticated());
    }
  }

  Future<void> _clearInvalidSession() async {
    try { _onSessionEnding?.call(); } catch (_) {}
    await _secureStorageService.clearAuthData();
    await _clearPrivateCaches();

    if (!isClosed) {
      emit(const AuthSessionState.unauthenticated());
    }
  }
}
