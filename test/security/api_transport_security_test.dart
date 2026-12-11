import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/network/api_constants.dart';
import 'package:luqma_app/core/network/api_url_policy.dart';
import 'package:luqma_app/core/network/dio_client.dart';
import 'package:luqma_app/core/network/https_only_interceptor.dart';
import 'package:luqma_app/core/network/retry_interceptor.dart';
import 'package:luqma_app/core/storage/secure_storage_service.dart';
import 'package:luqma_app/core/utils/diagnostic_log.dart';

class _Storage extends Fake implements SecureStorageService {}

class _RecordingAdapter implements HttpClientAdapter {
  final seen = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    seen.add(options);
    return ResponseBody.fromString(
      '{}',
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _FailingAdapter implements HttpClientAdapter {
  _FailingAdapter(this.type);
  final DioExceptionType type;
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    throw DioException(requestOptions: options, type: type);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('configured API origin is HTTPS and has no credentials', () {
    expect(
      () => ApiUrlPolicy.enforceHttpsBaseUrl(ApiConstants.baseUrl),
      returnsNormally,
    );
    final uri = Uri.parse(ApiConstants.baseUrl);
    expect(uri.scheme, 'https');
    expect(uri.userInfo, isEmpty);
    expect(uri.host, isNotEmpty);
  });

  test('http and credentialed origins are rejected', () {
    expect(
      () => ApiUrlPolicy.enforceHttpsBaseUrl('http://example.test'),
      throwsStateError,
    );
    expect(
      () => ApiUrlPolicy.enforceHttpsBaseUrl('https://user:secret@example.test'),
      throwsStateError,
    );
    expect(
      () => ApiUrlPolicy.enforceHttpsBaseUrl('not a url'),
      throwsStateError,
    );
  });

  test('only the configured host on port 443 is allowed', () {
    const host = 'staging.example.test';
    expect(
      ApiUrlPolicy.isAllowedApiUri(
        Uri.parse('https://staging.example.test/api/Cart/GetMyCart'),
        allowedHost: host,
      ),
      isTrue,
    );
    expect(
      ApiUrlPolicy.isAllowedApiUri(
        Uri.parse('http://staging.example.test/api/Cart/GetMyCart'),
        allowedHost: host,
      ),
      isFalse,
    );
    expect(
      ApiUrlPolicy.isAllowedApiUri(
        Uri.parse('https://other.example.test/api/Cart/GetMyCart'),
        allowedHost: host,
      ),
      isFalse,
    );
    expect(
      ApiUrlPolicy.isAllowedApiUri(
        Uri.parse('https://staging.example.test:8443/api/Cart/GetMyCart'),
        allowedHost: host,
      ),
      isFalse,
    );
  });

  test('redirect following is off on the request before it is sent', () async {
    final client = DioClient(_Storage());
    addTearDown(() => client.dio.close(force: true));
    final adapter = _RecordingAdapter();
    client.dio.httpClientAdapter = adapter;

    await client.dio.get<void>('/api/MainCategory/GetAll');

    expect(adapter.seen, hasLength(1));
    expect(adapter.seen.single.followRedirects, isFalse);
    expect(adapter.seen.single.maxRedirects, 0);
    expect(adapter.seen.single.uri.scheme, 'https');
  });

  test('production client does not follow redirects and pins the host check', () {
    final client = DioClient(_Storage());
    addTearDown(() => client.dio.close(force: true));
    expect(client.dio.options.baseUrl, ApiConstants.baseUrl);
    expect(client.dio.options.followRedirects, isFalse);
    expect(client.dio.options.maxRedirects, 0);
    expect(
      client.dio.interceptors.whereType<HttpsOnlyInterceptor>(),
      isNotEmpty,
    );
    expect(client.dio.interceptors.whereType<RetryInterceptor>(), isNotEmpty);
  });

  test('interceptor blocks cleartext and foreign hosts before they are sent', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1'));
    addTearDown(() => dio.close(force: true));
    var sent = 0;
    dio.interceptors.add(HttpsOnlyInterceptor('staging.example.test'));
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      sent++;
      handler.resolve(Response(requestOptions: options, statusCode: 200));
    }));

    await expectLater(
      dio.get<void>('/api/MainCategory/GetAll'),
      throwsA(isA<DioException>().having(
        (error) => error.type,
        'type',
        DioExceptionType.badCertificate,
      )),
    );
    expect(sent, 0);
  });

  test('backoff grows, includes jitter, and stays capped', () {
    final first = retryBackoff(
      attempt: 0,
      baseDelay: const Duration(milliseconds: 700),
      jitter: const Duration(milliseconds: 10),
    );
    final second = retryBackoff(
      attempt: 1,
      baseDelay: const Duration(milliseconds: 700),
      jitter: const Duration(milliseconds: 10),
    );
    final capped = retryBackoff(
      attempt: 8,
      baseDelay: const Duration(milliseconds: 700),
      jitter: const Duration(milliseconds: 10),
    );
    expect(second, greaterThan(first));
    expect(capped, lessThanOrEqualTo(const Duration(milliseconds: 8250)));
  });

  test('a non-idempotent POST is not retried after the server may have seen it', () async {
    final dio = Dio();
    final adapter = _FailingAdapter(DioExceptionType.receiveTimeout);
    dio.httpClientAdapter = adapter;
    addTearDown(() => dio.close(force: true));
    dio.interceptors.add(RetryInterceptor(
      dio: dio,
      delayFor: (_) => Duration.zero,
    ));

    await expectLater(
      dio.post<void>('/api/Order/Checkout', data: const {
        'orderType': 0,
        'paymentMethod': 0,
      }),
      throwsA(isA<DioException>()),
    );
    expect(adapter.calls, 1);
  });

  test('checkout stays single-shot even on a connection timeout', () async {
    final dio = Dio();
    final adapter = _FailingAdapter(DioExceptionType.connectionTimeout);
    dio.httpClientAdapter = adapter;
    addTearDown(() => dio.close(force: true));
    dio.interceptors.add(RetryInterceptor(
      dio: dio,
      delayFor: (_) => Duration.zero,
    ));

    await expectLater(
      dio.post<void>(
        '/api/Order/Checkout',
        options: Options(extra: {RetryInterceptor.disableKey: true}),
      ),
      throwsA(isA<DioException>()),
    );
    expect(adapter.calls, 1);
  });

  test('a safe GET is retried only up to the configured limit', () async {
    final dio = Dio();
    final adapter = _FailingAdapter(DioExceptionType.connectionTimeout);
    dio.httpClientAdapter = adapter;
    addTearDown(() => dio.close(force: true));
    dio.interceptors.add(RetryInterceptor(
      dio: dio,
      maxRetries: 2,
      delayFor: (_) => Duration.zero,
    ));

    await expectLater(
      dio.get<void>('/api/Store/GetAll'),
      throwsA(isA<DioException>()),
    );
    expect(adapter.calls, 3);
  });

  test('diagnostics are not built or printed when disabled', () {
    var built = false;
    logDiagnostic(() {
      built = true;
      return 'Bearer super-secret';
    }, enabled: false);
    expect(built, isFalse);
  });

  test('diagnostic redaction strips bearer tokens', () {
    expect(
      redactDiagnostics('Authorization: Bearer super-secret token tail'),
      'Authorization: Bearer [redacted] token tail',
    );
  });

  test('diagnostic redaction strips passwords, phones, emails, and jwts', () {
    const jwt = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiIxIn0.s3cr3tsig';
    final redacted = redactDiagnostics(
      'password=hunter2 phone +201001234567 mail a@example.test jwt $jwt',
    );
    expect(redacted, isNot(contains('hunter2')));
    expect(redacted, isNot(contains('+201001234567')));
    expect(redacted, isNot(contains('a@example.test')));
    expect(redacted, isNot(contains('eyJhbGci')));
  });
}
