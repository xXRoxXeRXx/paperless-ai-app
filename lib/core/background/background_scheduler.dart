import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workmanager/workmanager.dart';

/// Runs the Watched Folder sync in the background while the app is closed
/// (device seam): a periodic job, and a run right away.
abstract interface class BackgroundScheduler {
  /// Registers the periodic job, or updates its network constraint: an
  /// unmetered network when [unmeteredOnly], else any.
  Future<void> schedule({required bool unmeteredOnly});

  /// Cancels the periodic job.
  Future<void> cancel();

  /// Runs the job once as soon as the network allows, besides the
  /// periodic runs.
  Future<void> runNow({required bool unmeteredOnly});
}

/// [BackgroundScheduler] with Android's WorkManager (`workmanager`
/// package). Its runs start `watchedFolderCallbackDispatcher` in a
/// background isolate.
class WorkmanagerScheduler implements BackgroundScheduler {
  const WorkmanagerScheduler();

  /// The task every run carries.
  static const task = 'watched-folders';
  static const _periodic = 'watched-folders-periodic';
  static const _once = 'watched-folders-now';

  /// The shortest interval WorkManager allows.
  static const interval = Duration(minutes: 15);

  static Constraints _constraints(bool unmeteredOnly) => Constraints(
    networkType: unmeteredOnly ? NetworkType.unmetered : NetworkType.connected,
  );

  @override
  Future<void> schedule({required bool unmeteredOnly}) =>
      Workmanager().registerPeriodicTask(
        _periodic,
        task,
        frequency: interval,
        constraints: _constraints(unmeteredOnly),
        // Keeps the schedule, but takes the new constraint.
        existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      );

  @override
  Future<void> cancel() => Workmanager().cancelByUniqueName(_periodic);

  @override
  Future<void> runNow({required bool unmeteredOnly}) =>
      Workmanager().registerOneOffTask(
        _once,
        task,
        constraints: _constraints(unmeteredOnly),
        existingWorkPolicy: ExistingWorkPolicy.keep,
      );
}

/// The app's [BackgroundScheduler]. Tests override it with a fake.
final backgroundSchedulerProvider = Provider<BackgroundScheduler>(
  (ref) => const WorkmanagerScheduler(),
);
