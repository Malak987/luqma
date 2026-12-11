/// Rules for the API origin. The mobile client is untrusted; these checks only
/// stop the app from calling a non-HTTPS or credential-bearing origin. They do
/// not hide the URL and they do not replace backend authorization.
library;

final class ApiUrlPolicy {
  const ApiUrlPolicy._();

  static void enforceHttpsBaseUrl(String baseUrl) {
    final uri = Uri.tryParse(baseUrl);
    if (uri == null ||
        !uri.hasScheme ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw StateError(
        'API base URL must be HTTPS and must not embed credentials',
      );
    }
  }

  static String hostOf(String baseUrl) {
    enforceHttpsBaseUrl(baseUrl);
    return Uri.parse(baseUrl).host.toLowerCase();
  }

  /// True only for HTTPS on [allowedHost], with no userinfo and no non-443 port.
  static bool isAllowedApiUri(Uri uri, {required String allowedHost}) {
    if (uri.scheme != 'https' || uri.userInfo.isNotEmpty) return false;
    if (uri.host.toLowerCase() != allowedHost.toLowerCase()) return false;
    if (uri.hasPort && uri.port != 443) return false;
    return true;
  }
}
