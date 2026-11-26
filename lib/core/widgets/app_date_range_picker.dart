import 'package:material_ui/material_ui.dart';

/// Asks for a range of days; null when the user cancels. Feature code
/// uses this, never Material's date pickers directly.
Future<DateTimeRange?> showAppDateRangePicker(
  BuildContext context, {
  DateTimeRange? initial,
}) {
  final today = DateUtils.dateOnly(DateTime.now());
  return showDateRangePicker(
    context: context,
    firstDate: DateTime(1900),
    lastDate: today,
    initialDateRange: initial == null || initial.end.isAfter(today)
        ? null
        : initial,
  );
}
