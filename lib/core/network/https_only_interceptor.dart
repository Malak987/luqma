import 'package:dio/dio.dart';

import 'api_url_policy.dart';

/// Rejects any request or redirect whose final URI is not HTTPS on the
/// configured API host. This does not pin certificates and does not hide the
/// host. It stops a misconfigured call, or a redirect, from sending the
/// session token to another origin.
class HttpsOnlyInterceptor extends Interceptor {
  HttpsOnlyInterceptor(this.allowedHost);

  final String allowedHost;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (!ApiUrlPolicy.isAllowedApiUri(options.uri, allowedHost: allowedHost)) {
      handler.reject(_rejected(options));
      return;
    }
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    final redirected = response.redirects.any(
      (redirect) => !ApiUrlPolicy.isAllowedApiUri(
        redirect.location,
        allowedHost: allowedHost,
      ),
    );
    if (redirected ||
        !ApiUrlPolicy.isAllowedApiUri(
          response.realUri,
          allowedHost: allowedHost,
        )) {
      handler.reject(_rejected(response.requestOptions));
      return;
    }
    handler.next(response);
  }

  DioException _rejected(RequestOptions options) {
    options.headers.removeWhere(
      (key, _) => key.toLowerCase() == 'authorization',
    );
    return DioException(
      requestOptions: options,
      type: DioExceptionType.badCertificate,
      message: 'Blocked a non-HTTPS or off-host API request',
    );
  }
}
