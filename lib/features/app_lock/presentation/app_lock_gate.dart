import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_messenger.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'app_lock_controller.dart';
import 'lock_screen.dart';

/// Wraps the whole app: while the app lock holds, [child] keeps its state
/// but is not painted, and the [LockScreen] shows instead. Asks the device
/// to confirm the owner as soon as the app locks.
class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate> {
  late final AppLifecycleListener _lifecycle;

  /// True while the app is not in the foreground, including while the app
  /// switcher shows it: the system takes its preview then.
  bool _away = _isAway(WidgetsBinding.instance.lifecycleState);

  static bool _isAway(AppLifecycleState? state) =>
      state != null && state != AppLifecycleState.resumed;

  @override
  void initState() {
    super.initState();
    // Hide and show, not pause and resume: coming back passes through
    // hidden again, which must not start the background time anew.
    _lifecycle = AppLifecycleListener(
      onHide: () =>
          ref.read(appLockControllerProvider.notifier).movedToBackground(),
      onShow: () =>
          ref.read(appLockControllerProvider.notifier).returnedToForeground(),
      onStateChange: (state) {
        if (_isAway(state) != _away) setState(() => _away = _isAway(state));
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _promptUnlock() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      ref
          .read(appLockControllerProvider.notifier)
          .unlock(authPrompt(l10n, reason: l10n.appLockUnlockReason));
    });
  }

  /// Tells the user the lock they turned on does nothing until the device
  /// has a screen lock again.
  void _noticeInactive() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(appMessengerProvider)
          .show((l10n) => l10n.appLockInactive, waitForCurrent: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(appLockControllerProvider, (previous, next) {
      final wasLocked = previous?.value?.locked ?? false;
      if (next.value?.locked == true && !wasLocked) _promptUnlock();
      final wasInactive = previous?.value?.inactive ?? false;
      if (next.value?.inactive == true && !wasInactive) _noticeInactive();
    });
    final lock = ref.watch(appLockControllerProvider);
    // Until the choice is read, nothing shows: the lock may be on.
    final hidden = switch (lock.value) {
      null => true,
      final state => state.locked || (_away && state.settings.enabled),
    };
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: hidden,
          child: TickerMode(enabled: !hidden, child: widget.child),
        ),
        if (lock.value case final state? when state.locked)
          LockScreen(method: state.method)
        else if (hidden)
          const _Cover(),
      ],
    );
  }
}

/// A plain surface in place of the app's content.
class _Cover extends StatelessWidget {
  const _Cover();

  @override
  Widget build(BuildContext context) => ColoredBox(
    key: const Key('appLock.cover'),
    color: Theme.of(context).scaffoldBackgroundColor,
  );
}
