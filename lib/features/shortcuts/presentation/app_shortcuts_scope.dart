import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/launch_runner.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/home_widget/home_widget.dart';
import '../../../core/launch/pending_launch.dart';
import '../../../core/shortcuts/app_shortcuts.dart';
import '../../../l10n/generated/app_localizations.dart';

/// The workflows the app can be opened at in [locale]: none while
/// disconnected or while the Capabilities are not known yet, so neither
/// the app icon nor the Widget offers what the Instance cannot do.
final launchWorkflowItemsProvider = Provider.autoDispose
    .family<List<AppShortcutItem>, Locale>((ref, locale) {
      final connected = ref.watch(connectionControllerProvider).value;
      final capabilities = ref.watch(capabilitiesProvider).current;
      if (connected is! Connected || capabilities == null) return const [];
      final l10n = lookupAppLocalizations(locale);
      return [
        if (capabilities.upload.isAvailable) ...[
          AppShortcutItem(AppShortcut.scanPaper, l10n.shortcutScanPaper),
          AppShortcutItem(AppShortcut.uploadFile, l10n.shortcutUploadFile),
        ],
        AppShortcutItem(
          AppShortcut.searchDocuments,
          l10n.shortcutSearchDocuments,
        ),
        if (capabilities.archiveChat.isAvailable)
          AppShortcutItem(AppShortcut.archiveChat, l10n.shortcutArchiveChat),
      ];
    });

/// The Shortcuts the app icon offers in [locale]: the
/// [launchWorkflowItemsProvider] ones that have an app icon image.
final appShortcutItemsProvider = Provider.autoDispose
    .family<List<AppShortcutItem>, Locale>(
      (ref, locale) => [
        for (final item in ref.watch(launchWorkflowItemsProvider(locale)))
          if (item.shortcut.icon != null) item,
      ],
    );

/// What the Widget shows in [locale]: the [launchWorkflowItemsProvider] ones,
/// or only "Open app" while disconnected.
///
/// Null while that is not known yet: on app start, before the connection
/// is read, and while connected but the Capabilities are still detected or
/// detection failed (such as offline). The Widget then keeps what it
/// showed, instead of falling back to "Open app" on every start.
final homeWidgetContentProvider = Provider.autoDispose
    .family<HomeWidgetContent?, Locale>((ref, locale) {
      final connection = ref.watch(connectionControllerProvider).value;
      if (connection == null) return null;
      if (connection is Connected &&
          ref.watch(capabilitiesProvider).current == null) {
        return null;
      }
      return HomeWidgetContent(
        actions: ref.watch(launchWorkflowItemsProvider(locale)),
        openAppTitle: lookupAppLocalizations(locale).widgetOpenApp,
      );
    });

/// Takes the Shortcuts the user picks on the app icon and the Widget
/// buttons the user taps to the [LaunchRunner], and keeps the app icon
/// and the Widget in step with [appShortcutItemsProvider] and
/// [homeWidgetContentProvider] in the app's language. Wraps the whole app,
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

  /// What was last handed to the Widget; null before the first time.
  HomeWidgetContent? _widgetShown;

  Locale? _locale;
  ProviderSubscription<List<AppShortcutItem>>? _items;
  ProviderSubscription<HomeWidgetContent?>? _widgetContent;

  @override
  void initState() {
    super.initState();
    // The Shortcut or Widget button that started the app may come at
    // once, while the tree builds; it is kept a moment later.
    void launch(AppShortcut shortcut) => scheduleMicrotask(() {
      if (mounted) requestLaunch(ref, ShortcutLaunch(shortcut));
    });
    ref.read(appShortcutsProvider).listen(launch);
    ref.read(homeWidgetProvider).listen(launch);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The app's language names the Shortcuts and Widget buttons: follow it.
    final locale = Localizations.localeOf(context);
    if (locale == _locale) return;
    _locale = locale;
    _items?.close();
    _items = ref.listenManual(
      appShortcutItemsProvider(locale),
      (_, items) => _show(items),
      fireImmediately: true,
    );
    _widgetContent?.close();
    _widgetContent = ref.listenManual(
      homeWidgetContentProvider(locale),
      (_, content) => _showOnWidget(content),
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

  void _showOnWidget(HomeWidgetContent? content) {
    // Not known yet: the Widget keeps what it showed.
    if (content == null || content == _widgetShown) return;
    _widgetShown = content;
    final homeWidget = ref.read(homeWidgetProvider);
    unawaited(Future.microtask(() => homeWidget.setContent(content)));
  }

  @override
  void dispose() {
    _items?.close();
    _widgetContent?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
