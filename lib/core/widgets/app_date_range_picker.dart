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

/// Asks for one day up to today; null when the user cancels. Feature code
/// uses this, never Material's date pickers directly.
Future<DateTime?> showAppDatePicker(
  BuildContext context, {
  required DateTime now,
  DateTime? initial,
}) {
  final today = DateUtils.dateOnly(now);
  return showDatePicker(
    context: context,
    firstDate: DateTime(1900),
    lastDate: today,
    currentDate: today,
    initialDate: initial == null || initial.isAfter(today) ? today : initial,
  );
}
