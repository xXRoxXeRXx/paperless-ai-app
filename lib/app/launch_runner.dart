import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/launch/pending_launch.dart';
import '../core/shortcuts/app_shortcuts.dart';
import '../features/app_lock/presentation/app_lock_controller.dart';
import '../features/documents/presentation/documents_search_header.dart';
import '../features/scan/presentation/scan_capture.dart';
import 'router.dart';

/// Hands [target], a Shortcut or Reminder the user picked, to the
/// [LaunchRunner] (for the Account [accountId], when it names one).
///
/// Dropped while Settings show: they are outside the App Shell, where
/// targets open, so it would open only on leaving them, by surprise.
void requestLaunch(WidgetRef ref, LaunchTarget target, {String? accountId}) {
  final location = ref.read(routerProvider).state.matchedLocation;
  if (AppRoutes.anyConnection.contains(location)) return;
  ref
      .read(pendingLaunchProvider.notifier)
      .request(target, accountId: accountId);
}

/// Opens the waiting [LaunchTarget] once the app can: it wraps the App
/// Shell, so it runs only while connected, and it waits until the app is
/// in the foreground and unlocked. The app lock is never passed by.
class LaunchRunner extends ConsumerStatefulWidget {
  const LaunchRunner({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<LaunchRunner> createState() => _LaunchRunnerState();
}

class _LaunchRunnerState extends ConsumerState<LaunchRunner> {
  late final AppLifecycleListener _lifecycle;
  bool _scheduled = false;

  @override
  void initState() {
    super.initState();
    // Coming back to the app may lock it first; the target waits for that.
    _lifecycle = AppLifecycleListener(onResume: () => setState(() {}));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  bool get _inForeground {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  void _open() {
    _scheduled = false;
    if (!mounted || !_ready) return;
    final target = ref.read(pendingLaunchProvider.notifier).take();
    // The user is busy with a dialog, sheet or the scanner: the target
    // would land behind it or start a second scan.
    if (_modalOpen || ref.read(scanInProgressProvider)) return;
    switch (target) {
      case null:
        return;
      case ShortcutLaunch(:final shortcut):
        _openShortcut(shortcut);
      case ReminderLaunch(:final documentId):
        context.go(AppRoutes.documentDetail(documentId));
    }
  }

  void _openShortcut(AppShortcut shortcut) {
    switch (shortcut) {
      case AppShortcut.archiveChat:
        context.go(AppRoutes.archiveChat);
      case AppShortcut.scanPaper:
        context.go(AppRoutes.documents);
        unawaited(startScan(context, ref));
      case AppShortcut.searchDocuments:
        context.go(AppRoutes.documents);
        ref.read(documentsSearchFocusRequestProvider.notifier).request();
    }
  }

  /// True while a dialog, sheet or menu covers the app.
  bool get _modalOpen {
    Route<dynamic>? top;
    // Only peeks at the top route: the first one tested is kept.
    Navigator.of(context, rootNavigator: true).popUntil((route) {
      top = route;
      return true;
    });
    return top is PopupRoute;
  }

  bool get _ready {
    final lock = ref.read(appLockControllerProvider).value;
    return lock != null && !lock.locked && _inForeground;
  }

  @override
  Widget build(BuildContext context) {
    final target = ref.watch(pendingLaunchProvider);
    ref.watch(appLockControllerProvider);
    if (target != null && _ready && !_scheduled) {
      _scheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _open());
    }
    return widget.child;
  }
}
