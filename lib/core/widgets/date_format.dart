import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../clock/day_range.dart';

/// A range of days such as `May 1, 2026 – Sep 30, 2026`, in the app's
/// language; an open end shows as `…`.
String formatDayRange(BuildContext context, DayRange range) {
  final format = DateFormat.yMMMd(
    Localizations.localeOf(context).toLanguageTag(),
  );
  String day(DateTime? d) => d == null ? '…' : format.format(d);
  return '${day(range.from)} – ${day(range.to)}';
}

/// A Document's created date (in the app's language) and correspondent,
/// such as `Oct 3, 2026 · ACME`; empty when neither is known.
String documentDateLine(
  BuildContext context,
  DateTime? created,
  String? correspondent,
) {
  final locale = Localizations.localeOf(context).toLanguageTag();
  return [
    if (created != null) DateFormat.yMMMd(locale).format(created),
    ?correspondent,
  ].join(' · ');
}
