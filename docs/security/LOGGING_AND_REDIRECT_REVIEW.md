# Logging and redirect review

Date: 2026-12-10. Branch: `security/production-readiness`.

## Redirects are disabled before the request is sent

The production API client is `DioClient` in `lib/core/network/dio_client.dart`. Its `BaseOptions` set `followRedirects: false` and `maxRedirects: 0` when the client is constructed. Dio copies those values onto `RequestOptions` before `HttpClientAdapter.fetch`. In dio 5.11.1, `IOHttpClientAdapter` assigns `request.followRedirects` and `request.maxRedirects` and only then calls `request.close()`, which is when the bytes are transmitted. A 301 or 302 is therefore not followed, and the bearer token is not sent to a `Location` host.

`test/security/api_transport_security_test.dart` records the `RequestOptions` inside `fetch` and expects `followRedirects` false, `maxRedirects` 0, and an `https` URI. That is the last point in the app before the HTTP library sends the request. The follow-up full suite, which includes that test, passed 1435 tests with 0 failures. See `docs/testing/QA_REPORT.md`.

`HttpsOnlyInterceptor` is a second check. It rejects a non-HTTPS or off-host URI before the rest of the chain, and it strips `Authorization` on that rejection. It is not the mechanism that disables following. The `BaseOptions` flag is.

The routes client is separate and is registered only when `LUQMA_ROUTES_URL` is set at compile time. `GoogleStoreRouteDistance` now sets `followRedirects: false` and `maxRedirects: 0` on the request options, and the registration site sets the same on `BaseOptions`. The existing route test asserts those options before the request is resolved. This client is not the catalog API. It still requires HTTPS and rejects userinfo. It was not pointed at production.

No other `Dio(`, `HttpClient(`, or `package:http` client was found under `lib/`. Image and map tile loads are not the API client. They were not changed, so catalog images and maps keep their existing behavior. A tile redirect was not tested.

k6 journey calls set `redirects: 0`. The loopback mock returned 302 for a probe path and recorded zero hits on the redirect target. That check does not apply to production, and the scripts still refuse the production host.

A real 301 or 302 from the API will now fail the call instead of being followed. Sampled customer routes on 2026-12-10 answered without a redirect. If a future gateway starts redirecting API calls, those calls will fail closed until the client is given the new HTTPS host on purpose. That is intentional.

## Logs

App logging sites under `lib/`:

| Site | When it runs | What it can contain |
| --- | --- | --- |
| `main.dart` | Profile and release replace `debugPrint` with a no-op | Nothing is printed |
| `logDiagnostic` | Debug only. The message function is not called otherwise | Redacts bearer tokens, JWT-shaped values, `password`/`otp`/`secret`/`token` assignments, emails, and phone-like numbers |
| Catalog GET diagnostic | Debug only | Path, Dio exception type, and status code. Not the response body |
| Catalog parse diagnostic | Debug only | Path or item index. Not the parser message, which could quote a body |
| Address setup | Debug only | Exception type. Not the exception text, stack, or address arguments |
| Splash readiness | Debug only | Exception type. Not the exception text or stack |
| `reportAndroidFcmError` | Debug Android only | A fixed category code. Not the Firebase error text, token, or payload |

No `print(` call remains under `lib/`. No `LogInterceptor` is attached. `GeneratedPluginRegistrant.java` logs a plugin class name only if registration throws. It does not log a token or a response body.

User-facing errors still use the existing localized strings. The catalog data source still puts a parse message into `RemoteException.message` if that path is shown by an existing screen. That text was not newly logged. Changing it would change the visible error, so it was left. It is not a release log.

Debug builds can still print a redacted diagnostic. Redaction is not a promise that a free-text address in some future log line will be caught. The current call sites do not interpolate addresses, passwords, phone numbers, or response bodies. A device logcat capture of a release build was NOT TESTED.

Test files print diagnostics during `flutter test`. Those prints are not in the app binary. They were not removed.

## What was not claimed

- A release logcat review. NOT TESTED.
- That image or map hosts refuse redirects. NOT TESTED, and not changed.
- That the server sends HSTS. The sampled response did not.
