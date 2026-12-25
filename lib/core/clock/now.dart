import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The current time, for whatever shows the date, depends on the time of
/// day or measures time passing (like the app lock). Tests override it to
/// pin the time or move it on.
final nowProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Waits for a while, for work that goes on after a pause. Tests override
/// it to move their clock on instead.
final waitProvider = Provider<Future<void> Function(Duration duration)>(
  (ref) => Future<void>.delayed,
);
