import 'package:intl/intl.dart';

/// [bytes] for people, in the number format of [locale]: `0 B`, `12 KB`,
/// `3.5 MB`, `1 GB` (steps of 1024, at most one decimal).
String formatByteSize(int bytes, String locale) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${NumberFormat('#,##0.#', locale).format(value)} ${units[unit]}';
}
