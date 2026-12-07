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
    void Function()? onSessionAuthenticated,
  })  : _secureStorageService = secureStorageService,
        _onSessionCleared = onSessionCleared,
        _accountDeletion = accountDeletion,
        _onSessionEnding = onSessionEnding,
        _onSessionAuthenticated = onSessionAuthenticated,
        super(const AuthSessionState.initial());

  final SecureStorageService _secureStorageService;
  final AccountDeletionRepository? _accountDeletion;
  bool _deleting = false;
  int _generation = 0;
  Future<void>? _clearing;

  Future<void> deleteAccount({required Future<bool> Function() confirm}) async {
    if (_deleting || isClosed) return;
    final repository = _accountDeletion;
    if (repository == null || state.status != AuthSessionStatus.authenticated) {
      throw const FailureException(Failure(FailureCode.invalidCredentials));
    }
    final generation = _generation;
    _deleting = true;
    try {
      final token = await _secureStorageService.getToken();
      if (token == null || token.isEmpty) {
        throw const FailureException(Failure(FailureCode.invalidCredentials));
      }
      if (!await confirm() ||
          isClosed ||
          state.status != AuthSessionStatus.authenticated ||
          await _secureStorageService.getToken() != token ||
          generation != _generation) return;
      await repository.deleteCurrentAccount(token);
      // A late response for an old session must not sign out the new account.
      if (!isClosed &&
          await _secureStorageService.getToken() == token &&
          generation == _generation) {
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
  final void Function()? _onSessionAuthenticated;

  Future<void> _clearPrivateCaches() async {
    try {
      await _onSessionCleared?.call();
    } catch (_) {}
  }

  Future<void> checkSession() async {
    final clearing = _clearing;
    if (clearing != null) await clearing;
    if (isClosed || state.status == AuthSessionStatus.checking) return;
    final generation = _generation;
    emit(const AuthSessionState.checking());

    DateTime? expiration;
    String? token;
    try {
      token = await _secureStorageService.getToken();
      expiration = DateTime.tryParse(
        await _secureStorageService.getExpiresAt() ?? '',
      );
    } catch (_) {
      token = null;
    }
    if (isClosed || generation != _generation) return;
    if (token == null ||
        token.isEmpty ||
        expiration == null ||
        !expiration.isAfter(DateTime.now().toUtc())) {
      await logout();
    } else {
      _onSessionAuthenticated?.call();
      emit(const AuthSessionState.authenticated());
    }
  }

  Future<void> logout() {
    final pending = _clearing;
    if (pending != null) return pending;
    _generation++;
    return _clearing = _clearSession().whenComplete(() {
      _clearing = null;
    });
  }

  Future<void> _clearSession() async {
    try {
      _onSessionEnding?.call();
    } catch (_) {}
    try {
      await _secureStorageService.clearAuthData();
    } finally {
      await _clearPrivateCaches();
      if (!isClosed) emit(const AuthSessionState.unauthenticated());
    }
  }
}
