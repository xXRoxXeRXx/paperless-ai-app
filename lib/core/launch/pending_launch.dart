import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../connection/connection_controller.dart';
import '../shortcuts/app_shortcuts.dart';

/// Where the app was asked to go from outside, such as a Shortcut on the
/// app icon, a Widget button or a tapped Reminder.
sealed class LaunchTarget {
  const LaunchTarget();
}

/// A Shortcut the user picked on the app icon, or a Widget button with the
/// same workflow.
final class ShortcutLaunch extends LaunchTarget {
  const ShortcutLaunch(this.shortcut);

  final AppShortcut shortcut;

  @override
  bool operator ==(Object other) =>
      other is ShortcutLaunch && other.shortcut == shortcut;

  @override
  int get hashCode => shortcut.hashCode;
}

/// A Reminder the user tapped: it opens the Document of its Calendar date.
final class ReminderLaunch extends LaunchTarget {
  const ReminderLaunch({required this.documentId});

  final int documentId;

  @override
  bool operator ==(Object other) =>
      other is ReminderLaunch && other.documentId == documentId;

  @override
  int get hashCode => documentId.hashCode;
}

/// Holds a [LaunchTarget] until the app can open it: connected to the
/// Account that was active when it came in, and unlocked. Taken once.
///
/// It is dropped when the connection settles on anything but connected
/// (no Account, signed out, failed) or when another Account becomes active
/// first: it was meant for the Account that was active.
class PendingLaunchController extends Notifier<LaunchTarget?> {
  /// The Account the target was meant for; null until it is known.
  String? _accountId;

  @override
  LaunchTarget? build() {
    ref.listen(connectionControllerProvider, (_, next) {
      if (state == null || next.isLoading && !next.hasValue) return;
      final status = next.value;
      if (next.hasError || status is! Connected) {
        drop();
      } else if (_accountId == null) {
        _accountId = status.account.id;
      } else if (_accountId != status.account.id) {
        drop();
      }
    });
    return null;
  }

  /// Keeps [target] for the app to open; drops it right away when no
  /// Account is connected. With [accountId], the target is meant for that
  /// Account (such as a Reminder of its Calendar) and is dropped as well
  /// when another one is, or becomes, the active Account.
  void request(LaunchTarget target, {String? accountId}) {
    final connection = ref.read(connectionControllerProvider);
    final status = connection.value;
    if (connection.hasError || (connection.hasValue && status is! Connected)) {
      return;
    }
    final active = status is Connected ? status.account.id : null;
    if (accountId != null && active != null && accountId != active) return;
    _accountId = accountId ?? active;
    state = target;
  }

  /// Hands out the waiting target and forgets it.
  LaunchTarget? take() {
    final target = state;
    drop();
    return target;
  }

  /// Forgets the waiting target, such as when the user did not unlock.
  void drop() {
    _accountId = null;
    state = null;
  }
}

/// The app's waiting [LaunchTarget], app-wide.
final pendingLaunchProvider =
    NotifierProvider<PendingLaunchController, LaunchTarget?>(
      PendingLaunchController.new,
    );
