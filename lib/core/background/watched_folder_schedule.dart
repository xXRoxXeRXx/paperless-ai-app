import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../upload/watched_folder_store.dart';
import 'background_scheduler.dart';

/// Keeps the background job in step with the Watched Folders of every
/// Account: registered while any syncs (not paused, nothing wrong), on an unmetered network unless a
/// folder may upload on any; cancelled once none is left. With [runNow],
/// also runs the job once as soon as the network allows. True when any
/// Watched Folder syncs.
typedef UpdateWatchedFolderSchedule = Future<bool> Function({bool runNow});

final updateWatchedFolderScheduleProvider =
    Provider<UpdateWatchedFolderSchedule>(
      (ref) => ({runNow = false}) async {
        final folders = (await ref.read(
          readAllWatchedFoldersProvider,
        )()).values.expand((f) => f).where((f) => f.active).toList();
        final scheduler = ref.read(backgroundSchedulerProvider);
        if (folders.isEmpty) {
          await scheduler.cancel();
          return false;
        }
        final unmeteredOnly = !folders.any((f) => f.allowMetered);
        await scheduler.schedule(unmeteredOnly: unmeteredOnly);
        if (runNow) await scheduler.runNow(unmeteredOnly: unmeteredOnly);
        return true;
      },
    );
