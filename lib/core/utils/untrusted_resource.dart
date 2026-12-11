/// Rules for values that arrived from the API or a notification payload.
///
/// These checks do not hide the API and they do not encrypt anything. They
/// only refuse schemes and phone strings the app did not mean to open.
abstract final class UntrustedResource {
  static final _whitespace = RegExp(r'\s');
  static final _phoneNoise = RegExp('[ ().-]');
  static final _phoneAllowed = RegExp(r'^[0-9+ ().-]+$');
  static final _phone = RegExp(r'^\+?[0-9]{6,15}$');

  /// An https URL with a host and no embedded credentials.
  ///
  /// Cleartext, `javascript:`, `intent:`, `file:`, and userinfo are refused.
  /// A non-default port is refused so a lookalike host cannot smuggle a
  /// different service through the external browser.
  static Uri? httpsLaunchUri(String? raw) {
    final value = raw?.trim() ?? '';
    if (value.isEmpty || _whitespace.hasMatch(value)) return null;
    final uri = Uri.tryParse(value);
    if (uri == null || !_isPublicHttps(uri)) return null;
    return uri;
  }

  /// A dialer URI, or null when the string is not a phone number.
  ///
  /// Spaces and ordinary separators are removed. Anything else, including
  /// extra schemes or control characters, is refused.
  static Uri? dialUri(String? raw) {
    final value = raw ?? '';
    if (value.isEmpty || !_phoneAllowed.hasMatch(value)) return null;
    final compact = value.replaceAll(_phoneNoise, '');
    if (!_phone.hasMatch(compact)) return null;
    return Uri(scheme: 'tel', path: compact);
  }

  /// An image URL the image widget may request.
  ///
  /// A relative path is resolved against [apiBase] and must stay on that host.
  /// An absolute URL must already be https. This does not make the picture
  /// authoritative for price, stock, or payment.
  static String? imageUrl(String? raw, {required Uri apiBase}) {
    final value = raw?.trim() ?? '';
    if (value.isEmpty || _whitespace.hasMatch(value)) return null;
    if (!apiBase.isScheme('https') || apiBase.host.isEmpty) return null;
    final parsed = Uri.tryParse(value);
    if (parsed == null) return null;
    if (parsed.hasScheme || parsed.hasAuthority) {
      return _isPublicHttps(parsed) ? parsed.toString() : null;
    }
    if (parsed.path.isEmpty || parsed.path.contains('..')) return null;
    final resolved = apiBase.resolveUri(parsed);
    if (resolved.scheme != 'https' ||
        resolved.host != apiBase.host ||
        resolved.userInfo.isNotEmpty) {
      return null;
    }
    return resolved.toString();
  }

  static bool _isPublicHttps(Uri uri) {
    if (uri.scheme != 'https' || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
      return false;
    }
    return !uri.hasPort || uri.port == 443;
  }
}
