final _httpDate = RegExp(
  r'^[A-Za-z]{3}, (\d{2}) ([A-Za-z]{3}) (\d{4}) (\d{2}):(\d{2}):(\d{2}) GMT$',
);
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Supports the delay in seconds and the usual HTTP-date form in UTC.
Duration retryAfterDelay(String? header, {DateTime? now}) {
  final value = header?.trim() ?? '';
  final seconds = int.tryParse(value);
  if (seconds != null && seconds >= 0) return Duration(seconds: seconds);
  final match = _httpDate.firstMatch(value);
  if (match != null) {
    final month = _months.indexOf(match[2]!) + 1;
    final day = int.parse(match[1]!);
    final hour = int.parse(match[4]!);
    final minute = int.parse(match[5]!);
    final second = int.parse(match[6]!);
    if (month > 0 &&
        day > 0 &&
        day <= 31 &&
        hour < 24 &&
        minute < 60 &&
        second < 60) {
      final date =
          DateTime.utc(int.parse(match[3]!), month, day, hour, minute, second);
      if (date.month == month) {
        final remaining = date.difference(now ?? DateTime.now());
        if (!remaining.isNegative) return remaining;
      }
    }
  }
  return const Duration(minutes: 1);
}
