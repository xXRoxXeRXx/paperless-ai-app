import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Runs a check later, but only while the app is in the foreground: a
/// scheduled check is dropped when the app leaves it, and the `onResume`
/// it was made with runs as soon as the app returns.
abstract interface class PollSchedule {
  /// True while the app is in the foreground.
  bool get isForeground;

  /// Runs the `onDue` it was made with after [delay], unless the app is in
  /// the background or a check is scheduled already.
  void schedule(Duration delay);

  /// Drops the scheduled check, if any.
  void cancel();

  void dispose();
}

/// Makes a [PollSchedule] that runs [onDue] when a scheduled check is due
/// and [onResume] when the app returns to the foreground.
typedef PollScheduleFactory = PollSchedule Function({
  required void Function() onResume,
  required void Function() onDue,
});

/// How the upload queue schedules its checks of the Processing Status.
/// Tests override it to decide when a check is due.
final pollScheduleProvider = Provider<PollScheduleFactory>(
  (ref) => LifecyclePollSchedule.new,
);

/// How the upload queue schedules its next look at the network while files
/// wait for an unmetered one. Tests override it to decide when it is due.
final networkCheckScheduleProvider = Provider<PollScheduleFactory>(
  (ref) => LifecyclePollSchedule.new,
);

/// How the upload queue schedules another try at saving what could not be
/// saved. Tests override it to decide when it is due.
final saveRetryScheduleProvider = Provider<PollScheduleFactory>(
  (ref) => LifecyclePollSchedule.new,
);

/// A [PollSchedule] on a [Timer], following the app's lifecycle.
class LifecyclePollSchedule implements PollSchedule {
  LifecyclePollSchedule({
    required void Function() onResume,
    required this.onDue,
  }) {
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _foreground = true;
        onResume();
      },
      onHide: () {
        _foreground = false;
        cancel();
      },
    );
  }

  /// Runs when a scheduled check is due.
  final void Function() onDue;

  late final AppLifecycleListener _lifecycle;
  var _foreground = true;
  Timer? _timer;

  @override
  bool get isForeground => _foreground;

  @override
  void schedule(Duration delay) {
    if (!_foreground || _timer != null) return;
    _timer = Timer(delay, () {
      _timer = null;
      onDue();
    });
  }

  @override
  void cancel() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    cancel();
  }
}
