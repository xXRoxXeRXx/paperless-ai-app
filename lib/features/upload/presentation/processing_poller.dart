import 'dart:math';

import '../../../core/instance/instance_error.dart';
import '../data/upload_item.dart';
import '../data/upload_repository.dart';
import 'poll_schedule.dart';

/// Follows the Processing Status of the stored files in the upload queue
/// until processing ends, for one connection.
class ProcessingPoller {
  ProcessingPoller({
    required this._repository,
    required this._schedule,
    required this.isCurrent,
    required this.items,
    required this.update,
    required this.onChecked,
  });

  /// How often a pending Processing Status is checked.
  static const interval = Duration(seconds: 3);

  final UploadRepository _repository;

  /// Belongs to the caller, which calls [check] when it is due.
  final PollSchedule _schedule;

  /// Whether the connection this was made for still is the current one;
  /// once it is not, answers are dropped.
  final bool Function() isCurrent;

  /// The queue as it is now.
  final List<UploadItem> Function() items;

  /// Moves the item with this id, if it is still processing, to the phase
  /// the function makes of its current one.
  final void Function(
    String id,
    UploadPhase Function(ProcessingPhase phase) change,
  )
  update;

  /// Runs after each round of checks; `ended` tells whether the processing
  /// of any file ended in it.
  final Future<void> Function({required bool ended}) onChecked;

  bool _checking = false;

  /// Schedules the next check while any Document is processing. After
  /// failed checks it waits twice as long for each.
  void scheduleNext() {
    if (_checking) return;
    final failures = [
      for (final item in items())
        if (item.phase case ProcessingPhase(
          :final checkFailures,
          statusUnknown: false,
        ))
          checkFailures,
    ];
    if (failures.isEmpty) return;
    _schedule.schedule(interval * (1 << failures.reduce(max)));
  }

  /// Checks the Processing Status of every stored Document that is still
  /// pending, then schedules the next check while any remains.
  Future<void> check() async {
    if (_checking || !isCurrent()) return;
    final pending = items().where((i) => i.processing).toList();
    if (pending.isEmpty) return;
    _schedule.cancel();
    _checking = true;
    var ended = false;
    try {
      for (final item in pending) {
        final followed = item.phase as ProcessingPhase;
        final target = followed.target;
        final id = followed.documentId;
        try {
          final result = await _repository.fetchProcessingUpdate(target);
          if (!isCurrent()) return;
          update(
            item.id,
            (_) => result == null
                ? ProcessingPhase(target)
                : StoredPhase(result.documentId ?? id, status: result.status),
          );
          if (result != null) ended = true;
        } on InstanceError catch (error) {
          if (!isCurrent()) return;
          update(
            item.id,
            (phase) => error is NotFoundError || error is MissingScopeError
                // Gone, or no longer readable: nothing left to follow.
                ? StoredPhase(id)
                // Unreachable for now: tried again later, then given up.
                : ProcessingPhase(
                    target,
                    checkFailures: phase.checkFailures + 1,
                  ),
          );
        }
      }
    } finally {
      _checking = false;
    }
    scheduleNext();
    await onChecked(ended: ended);
  }
}
