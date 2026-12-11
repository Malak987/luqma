import 'package:flutter/foundation.dart';

final _bearer = RegExp(r'Bearer\s+\S+', caseSensitive: false);
final _jwt = RegExp(r'eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}');
final _email = RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}');
final _phone = RegExp(r'(?<![\w.])(?:\+|00)?\d[\d\s().-]{7,}\d');
final _secretField = RegExp(
  r'(password|passwd|pwd|otp|secret|token)(\s*[:=]\s*)\S+',
  caseSensitive: false,
);
final _secretJson = RegExp(
  r'"(password|passwd|pwd|otp|secret|token)"\s*:\s*"[^"]*"',
  caseSensitive: false,
);

/// Removes tokens, passwords, emails, and phone-like numbers from a diagnostic
/// string. It does not make a raw response body safe to log.
String redactDiagnostics(String message) {
  return message
      .replaceAll(_bearer, 'Bearer [redacted]')
      .replaceAll(_jwt, '[redacted-jwt]')
      .replaceAllMapped(
        _secretField,
        (match) => '${match[1]}${match[2]}[redacted]',
      )
      .replaceAllMapped(
        _secretJson,
        (match) => '"${match[1]}":"[redacted]"',
      )
      .replaceAll(_email, '[redacted-email]')
      .replaceAll(_phone, '[redacted-phone]');
}

/// Debug-only diagnostic. [message] is not evaluated when diagnostics are off,
/// so release builds do not interpolate exception text into a log string.
void logDiagnostic(
  String Function() message, {
  bool enabled = kDebugMode,
}) {
  if (!enabled) return;
  debugPrint(redactDiagnostics(message()));
}
