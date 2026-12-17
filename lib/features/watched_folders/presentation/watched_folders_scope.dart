import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/background/watched_folder_schedule.dart';
import '../../../core/upload/folder_access.dart';

/// On app start, brings the background job in step with the Watched
/// Folders of every Account and runs one sync of them all, as soon as the
/// network allows. Nothing happens where Watched Folders are not offered.
class WatchedFoldersScope extends ConsumerStatefulWidget {
  const WatchedFoldersScope({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<WatchedFoldersScope> createState() =>
      _WatchedFoldersScopeState();
}

class _WatchedFoldersScopeState extends ConsumerState<WatchedFoldersScope> {
  @override
  void initState() {
    super.initState();
    if (ref.read(watchedFoldersSupportedProvider)) {
      unawaited(ref.read(updateWatchedFolderScheduleProvider)(runNow: true));
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
