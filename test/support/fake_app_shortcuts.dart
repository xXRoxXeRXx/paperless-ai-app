import 'package:paperless_ai/core/shortcuts/app_shortcuts.dart';

/// The Shortcuts on the app icon, as the system would keep and hand them
/// back (device seam).
class FakeAppShortcuts implements AppShortcuts {
  /// [launchedWith] stands for the Shortcut that started the app; it is
  /// handed out as soon as the app listens.
  FakeAppShortcuts({this.launchedWith});

  AppShortcut? launchedWith;
  void Function(AppShortcut shortcut)? _onLaunch;

  /// The Shortcuts currently on the app icon, as the user sees them.
  List<AppShortcutItem> items = const [];

  /// The titles of [items], in order.
  List<String> get titles => [for (final item in items) item.title];

  /// Simulates the user picking [shortcut] on the app icon while the app
  /// runs (or is in the background).
  void use(AppShortcut shortcut) => _onLaunch!(shortcut);

  @override
  void listen(void Function(AppShortcut shortcut) onLaunch) {
    _onLaunch = onLaunch;
    final initial = launchedWith;
    launchedWith = null;
    if (initial != null) onLaunch(initial);
  }

  @override
  Future<void> setShortcuts(List<AppShortcutItem> items) async =>
      this.items = List.unmodifiable(items);
}
