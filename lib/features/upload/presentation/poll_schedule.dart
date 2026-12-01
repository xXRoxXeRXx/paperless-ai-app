import 'dart:async';

import 'package:flutter/widgets.dart';

/// Runs a check later, but only while the app is in the foreground: a
/// scheduled check is dropped when the app leaves it, and [onResume] runs
/// as soon as the app returns.
class PollSchedule {
  PollSchedule({required void Function() onResume, required this.onDue}) {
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

  /// True while the app is in the foreground.
  bool get isForeground => _foreground;

  /// Runs [onDue] after [delay], unless the app is in the background or a
  /// check is scheduled already.
  void schedule(Duration delay) {
    if (!_foreground || _timer != null) return;
    _timer = Timer(delay, () {
      _timer = null;
      onDue();
    });
  }

  /// Drops the scheduled check, if any.
  void cancel() {
    _timer?.cancel();
    _timer = null;
  }

  void dispose() {
    _lifecycle.dispose();
    cancel();
  }
}
