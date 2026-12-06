import 'package:paperless_ai/features/upload/presentation/poll_schedule.dart';

/// A [PollSchedule] without timers or app lifecycle: the test sees what
/// was scheduled and decides when a check is due and when the app leaves
/// or returns to the foreground. Pass [create] as the
/// [pollScheduleProvider] override.
class FakePollSchedule implements PollSchedule {
  void Function()? _onResume;
  void Function()? _onDue;

  /// Every delay a check was scheduled with, in order.
  final List<Duration> delays = [];

  /// A check is scheduled and not yet due or cancelled.
  bool get isScheduled => _scheduled;
  var _scheduled = false;

  @override
  var isForeground = true;

  PollSchedule create({
    required void Function() onResume,
    required void Function() onDue,
  }) {
    _onResume = onResume;
    _onDue = onDue;
    return this;
  }

  /// The scheduled check is due.
  void due() {
    if (!_scheduled) throw StateError('No check is scheduled');
    _scheduled = false;
    _onDue!();
  }

  /// The app left the foreground.
  void hide() {
    isForeground = false;
    cancel();
  }

  /// The app returned to the foreground.
  void resume() {
    isForeground = true;
    _onResume!();
  }

  @override
  void schedule(Duration delay) {
    if (!isForeground || _scheduled) return;
    _scheduled = true;
    delays.add(delay);
  }

  @override
  void cancel() => _scheduled = false;

  @override
  void dispose() => cancel();
}
