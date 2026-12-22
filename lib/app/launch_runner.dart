import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/capabilities/capabilities.dart';
import '../core/launch/pending_launch.dart';
import '../core/shortcuts/app_shortcuts.dart';
import '../features/app_lock/presentation/app_lock_controller.dart';
import '../features/documents/presentation/documents_search_header.dart';
import '../features/scan/presentation/scan_capture.dart';
import '../features/shell/presentation/app_shell.dart';
import '../features/upload/presentation/upload_entry.dart';
import 'router.dart';

/// Hands [target], a Shortcut, Widget button or Reminder the user picked,
/// to the [LaunchRunner] (for the Account [accountId], when it names one).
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
/// in the foreground and unlocked. The app lock is never passed by. A
/// target that needs [Capabilities], such as Scan paper or Upload file,
/// also waits until they are known for the current connection.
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
    final pending = ref.read(pendingLaunchProvider);
    if (pending != null && _awaitsCapabilities(pending)) return;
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
        // The Shortcut may outlive the upload permission or belong to the
        // Account switched from: the upload would only fail.
        final caps = ref.read(capabilitiesProvider).current;
        if (caps != null && caps.upload.isAvailable) {
          unawaited(startScan(context, ref));
        }
      case AppShortcut.uploadFile:
        context.go(AppRoutes.documents);
        // Like Scan paper: the Widget may show a button the Account no
        // longer has.
        final caps = ref.read(capabilitiesProvider).current;
        if (caps != null && caps.upload.isAvailable) {
          unawaited(ref.read(uploadEntryProvider).pickAndUpload());
        }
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

  /// True while [target] depends on [Capabilities] that are still being
  /// detected for the current connection. After detection failed it no
  /// longer waits; the target then opens as if the Capability is missing.
  bool _awaitsCapabilities(LaunchTarget target) {
    // On Paperless-ngx there may be no Chat tab until they are detected.
    final awaitsChat =
        target == const ShortcutLaunch(AppShortcut.archiveChat) &&
        !ref.read(shownShellTabsProvider).contains(ShellTab.chat);
    if (!awaitsChat &&
        target != const ShortcutLaunch(AppShortcut.scanPaper) &&
        target != const ShortcutLaunch(AppShortcut.uploadFile)) {
      return false;
    }
    final caps = ref.read(capabilitiesProvider);
    return caps.current == null && !caps.detectionFailed;
  }

  bool get _ready {
    final lock = ref.read(appLockControllerProvider).value;
    return lock != null && !lock.locked && _inForeground;
  }

  @override
  Widget build(BuildContext context) {
    final target = ref.watch(pendingLaunchProvider);
    ref.watch(appLockControllerProvider);
    ref.watch(capabilitiesProvider);
    if (target != null &&
        _ready &&
        !_awaitsCapabilities(target) &&
        !_scheduled) {
      _scheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _open());
    }
    return widget.child;
  }
}
