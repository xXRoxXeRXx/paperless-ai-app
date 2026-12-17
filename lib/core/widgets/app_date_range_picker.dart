import 'package:material_ui/material_ui.dart';

/// Asks for a range of days; null when the user cancels. Feature code
/// uses this, never Material's date pickers directly.
Future<DateTimeRange?> showAppDateRangePicker(
  BuildContext context, {
  required DateTime now,
  DateTimeRange? initial,
}) {
  final today = DateUtils.dateOnly(now);
  return showDateRangePicker(
    context: context,
    firstDate: DateTime(1900),
    lastDate: today,
    currentDate: today,
    initialDateRange: initial == null || initial.end.isAfter(today)
        ? null
        : initial,
  );
}

/// Asks for one day up to today, or with [allowFuture] up to the year
/// 2100 (such as a due date); null when the user cancels. Feature code
/// uses this, never Material's date pickers directly.
Future<DateTime?> showAppDatePicker(
  BuildContext context, {
  required DateTime now,
  DateTime? initial,
  bool allowFuture = false,
}) {
  final today = DateUtils.dateOnly(now);
  final last = allowFuture ? DateTime(2100, 12, 31) : today;
  final first = DateTime(1900);
  return showDatePicker(
    context: context,
    firstDate: first,
    lastDate: last,
    currentDate: today,
    initialDate:
        initial == null || initial.isAfter(last) || initial.isBefore(first)
        ? today
        : initial,
  );
}
