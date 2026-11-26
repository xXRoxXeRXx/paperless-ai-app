import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/generated/app_localizations.dart';

/// Shows short messages from code that has no [BuildContext] of its own,
/// such as a share arriving from another app, on whatever screen is open.
class AppMessenger {
  final key = GlobalKey<ScaffoldMessengerState>();

  /// Shows the text [message] picks from the app's strings; nothing
  /// happens before the app shows its first screen.
  void show(String Function(AppLocalizations l10n) message) {
    final messenger = key.currentState;
    if (messenger == null) return;
    final l10n = AppLocalizations.of(messenger.context);
    messenger.showSnackBar(SnackBar(content: Text(message(l10n))));
  }
}

/// The app's [AppMessenger]; its [AppMessenger.key] belongs to the app's
/// ScaffoldMessenger.
final appMessengerProvider = Provider<AppMessenger>((ref) => AppMessenger());
