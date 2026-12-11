import 'dart:async';

import 'package:dio/dio.dart';
import 'package:luqma_app/core/network/api_constants.dart';
import 'package:luqma_app/core/network/api_url_policy.dart';
import 'package:luqma_app/core/network/https_only_interceptor.dart';
import 'package:luqma_app/core/network/retry_interceptor.dart';
import 'package:luqma_app/core/storage/secure_storage_service.dart';

class DioClient {
  DioClient(this._secureStorageService, {Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: ApiConstants.baseUrl,
                // A sleeping host can take 20-40s to answer its first call:
                // connect fast (and retry), but let the response wait.
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 45),
                sendTimeout: const Duration(seconds: 20),
                // Sampled customer routes answered without a redirect. Do not
                // follow one: a redirect could carry the bearer token off-host.
                followRedirects: false,
                maxRedirects: 0,
                headers: const {
                  'Accept': 'application/json',
                  'Content-Type': 'application/json',
                },
              ),
            ) {
    ApiUrlPolicy.enforceHttpsBaseUrl(ApiConstants.baseUrl);
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: _onRequest,
        onResponse: _onResponse,
        onError: _onError,
      ),
    );
    // Only for the real client: an injected Dio (tests, fakes) keeps exactly
    // the behaviour its caller configured.
    if (dio == null) {
      _dio.interceptors.add(
        HttpsOnlyInterceptor(ApiUrlPolicy.hostOf(ApiConstants.baseUrl)),
      );
      _dio.interceptors.add(RetryInterceptor(dio: _dio));
    }
  }

  /// Set this request extra to `true` only for protected endpoints.
  /// Requests without the flag are public and do not receive a stored token.
  static const String requiresAuthenticationExtraKey = 'requiresAuthentication';

  /// A user-scoped background job is valid only for this credential.
  static const String expectedAuthTokenExtraKey = 'expectedAuthToken';

  /// Pins a customer-scoped request to the same account on every retry.
  static const String expectedUserIdExtraKey = 'expectedUserId';

  final SecureStorageService _secureStorageService;
  final Dio _dio;
  static const _sessionKey = 'authenticatedRequestGeneration';
  int _generation = 0;
  bool _sessionEnding = false;
  Future<void> Function()? _onSessionRejected;
  CancelToken _sessionRequests = CancelToken();

  void startAuthenticatedSession() => _sessionEnding = false;

  void onSessionRejected(Future<void> Function() handler) {
    _onSessionRejected = handler;
  }

  void endAuthenticatedSession() {
    _sessionEnding = true;
    _generation++;
    _sessionRequests.cancel();
    _sessionRequests = CancelToken();
    _stripAuthorization(_dio.options.headers);
  }

  void _stripAuthorization(Map<String, dynamic> headers) {
    headers.removeWhere((key, _) => key.toLowerCase() == 'authorization');
  }

  bool _isStale(RequestOptions options) {
    final generation = options.extra[_sessionKey];
    return generation != null && (_sessionEnding || generation != _generation);
  }

  DioException _cancelled(RequestOptions options) {
    _stripAuthorization(options.headers);
    return DioException(requestOptions: options, type: DioExceptionType.cancel);
  }

  Dio get dio => _dio;

  Future<void> _onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final requiresAuthentication =
        options.extra[requiresAuthenticationExtraKey] == true;

    _stripAuthorization(options.headers);
    if (!requiresAuthentication) {
      handler.next(options);
      return;
    }

    options.extra.putIfAbsent(_sessionKey, () => _generation);
    options.cancelToken ??= _sessionRequests;
    if (_isStale(options) || options.cancelToken?.isCancelled == true) {
      handler.reject(_cancelled(options));
      return;
    }
    final expected = options.extra.remove(expectedAuthTokenExtraKey);
    if (expected != null) {
      // A token upload was pinned to these credentials. Automatic retries
      // must never discard that constraint.
      options.extra[RetryInterceptor.disableKey] = true;
    }
    final owner = options.extra[expectedUserIdExtraKey];
    final String? token;
    try {
      token = await _secureStorageService.getToken();
      if (owner is String && !await _matchesAccount(owner, token)) {
        handler.reject(DioException(
          requestOptions: options,
          type: DioExceptionType.cancel,
        ));
        return;
      }
    } catch (_) {
      handler.reject(DioException(
        requestOptions: options,
        type: DioExceptionType.cancel,
      ));
      return;
    }
    if (_isStale(options) ||
        options.cancelToken?.isCancelled == true ||
        (expected != null && expected != token)) {
      handler.reject(_cancelled(options));
      return;
    }
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }

    handler.next(options);
  }

  Future<bool> _matchesAccount(String owner, String? token) async {
    if (token == null || token.isEmpty) return false;
    final userId = await _secureStorageService.getUserId();
    // Read the token again to detect a session replacement during the lookup.
    return userId?.trim().toLowerCase() == owner.trim().toLowerCase() &&
        await _secureStorageService.getToken() == token;
  }

  void _onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    if (_isStale(response.requestOptions)) {
      handler.reject(_cancelled(response.requestOptions));
      return;
    }
    handler.next(response);
  }

  void _onError(
    DioException error,
    ErrorInterceptorHandler handler,
  ) {
    if (_isStale(error.requestOptions)) {
      handler.next(_cancelled(error.requestOptions));
      return;
    }
    final rejectSession = _onSessionRejected;
    if (rejectSession != null &&
        error.response?.statusCode == 401 &&
        error.requestOptions.extra[_sessionKey] != null &&
        error.requestOptions.headers['Authorization'] != null) {
      unawaited(rejectSession().catchError((Object _) {}));
    }
    handler.next(error);
  }
}
