import 'package:material_ui/material_ui.dart';

/// Replaces any current [SnackBar] on [messenger] with one showing [message]
/// and an optional [action]. Does nothing if [messenger] is no longer mounted.
void showAppSnackBar(
  ScaffoldMessengerState messenger,
  String message, {
  SnackBarAction? action,
}) {
  if (!messenger.mounted) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), action: action));
}
