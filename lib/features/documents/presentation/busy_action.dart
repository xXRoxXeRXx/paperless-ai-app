import 'package:material_ui/material_ui.dart';

import '../../../core/connection/account_work.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/widgets/app_snack_bar.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Runs the actions of a sheet: [busy] while one runs, then a snackbar with
/// its outcome.
mixin BusyAction<T extends StatefulWidget> on State<T> {
  var _busy = false;

  /// Whether an action is running; the sheet disables its controls then.
  bool get busy => _busy;

  /// Runs [action] and shows [done], or [failed] with the reason when it
  /// throws. The message shows even if the sheet was closed meanwhile, but
  /// an [AccountChanged] shows none: the user left the Account.
  Future<void> runBusy(
    Future<void> Function() action, {
    required String done,
    required String Function(String reason) failed,
  }) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await action();
      showAppSnackBar(messenger, done);
    } on AccountChanged {
      // Nothing to tell.
    } catch (error) {
      showAppSnackBar(messenger, failed(errorText(l10n, error)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
