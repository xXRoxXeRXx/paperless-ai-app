import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/launch_runner.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/launch/pending_launch.dart';
import '../../../core/shortcuts/app_shortcuts.dart';
import '../../../l10n/generated/app_localizations.dart';

/// The Shortcuts the app icon offers in [locale]: none while disconnected
/// or while the Capabilities are not known yet, so the app icon never
/// offers what the Instance cannot do.
final appShortcutItemsProvider = Provider.autoDispose
    .family<List<AppShortcutItem>, Locale>((ref, locale) {
      final connected = ref.watch(connectionControllerProvider).value;
      final capabilities = ref.watch(capabilitiesProvider).current;
      if (connected is! Connected || capabilities == null) return const [];
      final l10n = lookupAppLocalizations(locale);
      return [
        if (capabilities.upload.isAvailable)
          AppShortcutItem(AppShortcut.scanPaper, l10n.shortcutScanPaper),
        AppShortcutItem(
          AppShortcut.searchDocuments,
          l10n.shortcutSearchDocuments,
        ),
        if (capabilities.archiveChat.isAvailable)
          AppShortcutItem(AppShortcut.archiveChat, l10n.shortcutArchiveChat),
      ];
    });

/// Takes the Shortcuts the user picks on the app icon to the
/// [LaunchRunner], and keeps the Shortcuts on the app icon in step with
/// [appShortcutItemsProvider] in the app's language. Wraps the whole app,
/// so it runs as long as the app does.
class AppShortcutsScope extends ConsumerStatefulWidget {
  const AppShortcutsScope({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppShortcutsScope> createState() => _AppShortcutsScopeState();
}

class _AppShortcutsScopeState extends ConsumerState<AppShortcutsScope> {
  /// What was last handed to the app icon; null before the first time.
  List<AppShortcutItem>? _shown;

  Locale? _locale;
  ProviderSubscription<List<AppShortcutItem>>? _items;

  @override
  void initState() {
    super.initState();
    // The Shortcut that started the app may come at once, while the tree
    // builds; it is kept a moment later.
    ref
        .read(appShortcutsProvider)
        .listen(
          (shortcut) => scheduleMicrotask(() {
            if (mounted) requestLaunch(ref, ShortcutLaunch(shortcut));
          }),
        );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The app's language names the Shortcuts: follow it.
    final locale = Localizations.localeOf(context);
    if (locale == _locale) return;
    _locale = locale;
    _items?.close();
    _items = ref.listenManual(
      appShortcutItemsProvider(locale),
      (_, items) => _show(items),
      fireImmediately: true,
    );
  }

  void _show(List<AppShortcutItem> items) {
    if (_shown != null && listEquals(items, _shown)) return;
    _shown = items;
    final shortcuts = ref.read(appShortcutsProvider);
    // Called while the tree builds the first time: the platform call
    // starts just after.
    unawaited(Future.microtask(() => shortcuts.setShortcuts(items)));
  }

  @override
  void dispose() {
    _items?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
