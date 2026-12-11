/// An event's timestamp is independent of the device used to display it.
DateTime? notificationEventTime({
  Object? createdAt,
  DateTime? sentTime,
  DateTime? receivedAt,
}) =>
    _parseInstant(createdAt) ?? sentTime?.toUtc() ?? receivedAt?.toUtc();

DateTime? _parseInstant(Object? value) {
  final text = switch (value) {
    String value => value.trim(),
    int value => value.toString(),
    _ => '',
  };
  if (RegExp(r'^(\d{10}|\d{13})$').hasMatch(text)) {
    final epoch = int.parse(text);
    return DateTime.fromMillisecondsSinceEpoch(
      text.length == 10 ? epoch * 1000 : epoch,
      isUtc: true,
    );
  }
  // A zone-less timestamp is ambiguous across devices. Reject normalized
  // invalid dates such as 2026-02-31 before DateTime parses them.
  final match = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2}):(\d{2})(?:\.\d+)?(?:[Zz]|[+-](?:[01]\d|2[0-3]):?[0-5]\d)$',
  ).firstMatch(text);
  if (match == null) return null;
  final year = int.parse(match[1]!);
  final month = int.parse(match[2]!);
  final day = int.parse(match[3]!);
  final date = DateTime.utc(year, month, day);
  if (date.year != year ||
      date.month != month ||
      date.day != day ||
      int.parse(match[4]!) > 23 ||
      int.parse(match[5]!) > 59 ||
      int.parse(match[6]!) > 59) return null;
  return DateTime.tryParse(text)?.toUtc();
}
