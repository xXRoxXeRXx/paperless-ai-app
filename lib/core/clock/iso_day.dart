final _isoDayPattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

/// Formats [day] as `YYYY-MM-DD`, using its local calendar fields.
String formatIsoDay(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

/// Parses a strict `YYYY-MM-DD` string as a local date at midnight; returns
/// null for any other value.
DateTime? tryParseIsoDay(Object? value) {
  if (value is! String) return null;
  final match = _isoDayPattern.firstMatch(value);
  if (match == null) return null;
  return DateTime(
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
  );
}

/// Parses `YYYY-MM-DD` as a local date at midnight, or a full ISO-8601
/// timestamp converted to local time; returns null for non-strings or
/// unparseable values.
DateTime? tryParseIsoDateOrDay(Object? value) {
  if (value is! String) return null;
  return tryParseIsoDay(value) ?? DateTime.tryParse(value)?.toLocal();
}
