import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/widgets/app_snack_bar.dart';
import '../l10n/generated/app_localizations.dart';

/// Shows short messages from code that has no [BuildContext] of its own,
/// such as a share arriving from another app or a direct upload starting,
/// on whatever screen is open.
class AppMessenger {
  final key = GlobalKey<ScaffoldMessengerState>();

  /// Shows the text [message] picks from the app's strings, with an optional
  /// action button; nothing happens before the app shows its first screen.
  /// It replaces the current message, or waits for it with
  /// [waitForCurrent] (see [showAppSnackBar]).
  void show(
    String Function(AppLocalizations l10n) message, {
    String Function(AppLocalizations l10n)? actionLabel,
    VoidCallback? onAction,
    bool waitForCurrent = false,
  }) {
    final messenger = key.currentState;
    if (messenger == null) return;
    final l10n = AppLocalizations.of(messenger.context);
    showAppSnackBar(
      messenger,
      message(l10n),
      action: actionLabel != null && onAction != null
          ? SnackBarAction(label: actionLabel(l10n), onPressed: onAction)
          : null,
      waitForCurrent: waitForCurrent,
    );
  }
}

/// The app's [AppMessenger]; its [AppMessenger.key] belongs to the app's
/// ScaffoldMessenger.
final appMessengerProvider = Provider<AppMessenger>((ref) => AppMessenger());
