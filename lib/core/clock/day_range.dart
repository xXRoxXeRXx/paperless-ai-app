import 'package:flutter/foundation.dart';

import 'iso_day.dart';

/// An inclusive range of days; either end may be open. Only the date part
/// counts.
@immutable
class DayRange {
  const DayRange({this.from, this.to});

  /// Any day.
  static const any = DayRange();

  final DateTime? from;
  final DateTime? to;

  bool get isAny => from == null && to == null;

  /// `YYYY-MM-DD`, as the Instance expects days.
  static String format(DateTime d) => formatIsoDay(d);

  @override
  bool operator ==(Object other) =>
      other is DayRange && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);
}
