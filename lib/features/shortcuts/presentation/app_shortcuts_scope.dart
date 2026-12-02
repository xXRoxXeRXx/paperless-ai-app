import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/launch/pending_launch.dart';
import '../../../core/shortcuts/app_shortcuts.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Takes the Shortcuts the user picks on the app icon into the
/// [pendingLaunchProvider], and keeps the Shortcuts on the app icon in step
/// with the active Account's Capabilities and the app's language. Wraps the
/// whole app, so it runs as long as the app does.
///
/// No Shortcuts while disconnected or while the Capabilities are not known
/// yet: the app icon never offers what the Instance cannot do.
class AppShortcutsScope extends ConsumerStatefulWidget {
  const AppShortcutsScope({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppShortcutsScope> createState() => _AppShortcutsScopeState();
}

class _AppShortcutsScopeState extends ConsumerState<AppShortcutsScope> {
  /// What was last handed to the app icon; null before the first time.
  List<AppShortcutItem>? _shown;

  @override
  void initState() {
    super.initState();
    // The Shortcut that started the app may come at once, while the tree
    // builds; it is kept a moment later.
    ref
        .read(appShortcutsProvider)
        .listen(
          (shortcut) => scheduleMicrotask(() {
            if (!mounted || _onSettings) return;
            ref
                .read(pendingLaunchProvider.notifier)
                .request(ShortcutLaunch(shortcut));
          }),
        );
  }

  /// True while Settings show. They are outside the App Shell, where
  /// targets open, so a Shortcut used there would open only on leaving
  /// them, by surprise; it is dropped instead.
  bool get _onSettings => AppRoutes.anyConnection.contains(
    ref.read(routerProvider).state.matchedLocation,
  );

  List<AppShortcutItem> _items(AppLocalizations l10n) {
    final connected = ref.watch(connectionControllerProvider).value;
    final detected = ref.watch(capabilitiesProvider);
    // While detecting again, and after it failed, the value is still the
    // one of the previous connection, such as the Account switched from.
    final capabilities = detected.isLoading || detected.hasError
        ? null
        : detected.value;
    if (connected is! Connected || capabilities == null) return const [];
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
  }

  @override
  Widget build(BuildContext context) {
    final items = _items(AppLocalizations.of(context));
    if (_shown == null || !listEquals(items, _shown)) {
      _shown = items;
      unawaited(ref.read(appShortcutsProvider).setShortcuts(items));
    }
    return widget.child;
  }
}
