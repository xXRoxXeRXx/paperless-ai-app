import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quick_actions/quick_actions.dart';

/// The workflows the app opens at from outside: the Shortcuts on its icon
/// (a long-press on Android and iOS) and the buttons of the Widget.
enum AppShortcut {
  scanPaper('shortcut_scan_paper'),

  /// Offered by the Widget only, not on the app icon.
  uploadFile(null),
  searchDocuments('shortcut_search_documents'),
  archiveChat('shortcut_archive_chat');

  const AppShortcut(this.icon);

  /// The native image the app icon menu shows beside the title: an
  /// Android drawable and an iOS asset catalog image of this name. Null
  /// for a workflow the app icon does not offer.
  final String? icon;

  /// The id the platform hands back when the Shortcut is used.
  String get type => name;

  static AppShortcut? fromType(String type) {
    for (final shortcut in values) {
      if (shortcut.type == type) return shortcut;
    }
    return null;
  }
}

/// One workflow as offered on the app icon or the Widget, with its
/// localized title.
class AppShortcutItem {
  const AppShortcutItem(this.shortcut, this.title);

  final AppShortcut shortcut;
  final String title;

  @override
  bool operator ==(Object other) =>
      other is AppShortcutItem &&
      other.shortcut == shortcut &&
      other.title == title;

  @override
  int get hashCode => Object.hash(shortcut, title);
}

/// The Shortcuts on the app icon (device seam).
abstract interface class AppShortcuts {
  /// Calls [onLaunch] with each Shortcut the user picks, the one that
  /// started the app included. Call once.
  void listen(void Function(AppShortcut shortcut) onLaunch);

  /// Replaces the Shortcuts on the app icon with [items]; none when empty.
  Future<void> setShortcuts(List<AppShortcutItem> items);
}

/// [AppShortcuts] with the system app icon menu: Android app shortcuts and
/// iOS Home Screen quick actions.
class DeviceAppShortcuts implements AppShortcuts {
  const DeviceAppShortcuts();

  static const _plugin = QuickActions();

  @override
  void listen(void Function(AppShortcut shortcut) onLaunch) {
    _plugin.initialize((type) {
      final shortcut = AppShortcut.fromType(type);
      if (shortcut != null) onLaunch(shortcut);
    });
  }

  @override
  Future<void> setShortcuts(List<AppShortcutItem> items) => items.isEmpty
      ? _plugin.clearShortcutItems()
      : _plugin.setShortcutItems([
          for (final item in items)
            ShortcutItem(
              type: item.shortcut.type,
              localizedTitle: item.title,
              icon: item.shortcut.icon,
            ),
        ]);
}

/// The app's [AppShortcuts]. Override in tests with a fake.
final appShortcutsProvider = Provider<AppShortcuts>(
  (ref) => const DeviceAppShortcuts(),
);
