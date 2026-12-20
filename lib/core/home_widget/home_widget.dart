import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shortcuts/app_shortcuts.dart';

/// The scheme of the links the Widget opens the app with. Kept apart from
/// the single sign-on callback scheme (ADR 0006).
const homeWidgetScheme = 'io.github.xxroxxerxx.paperlessai.widget';

/// The link a Widget button opens the app with: [shortcut]'s workflow, or
/// just the app when null ("Open app").
Uri homeWidgetLink(AppShortcut? shortcut) => Uri(
  scheme: homeWidgetScheme,
  host: 'open',
  path: shortcut == null ? null : '/${shortcut.type}',
);

/// The workflow a Widget [link] asks for, or null for anything but one of
/// the known actions: such a link only opens the app.
///
/// Any app or website can open such a link, so it is read strictly: the
/// scheme, the host `open` and one known action, nothing else. It may only
/// open a screen, never act.
AppShortcut? homeWidgetAction(String link) {
  final uri = Uri.tryParse(link);
  if (uri == null ||
      uri.scheme != homeWidgetScheme ||
      uri.host != 'open' ||
      uri.hasPort ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      uri.pathSegments.length != 1) {
    return null;
  }
  return AppShortcut.fromType(uri.pathSegments.single);
}

/// What the Widget shows: one button per action, labelled in the app's
/// language, or, with no [actions], one "Open app" button labelled
/// [openAppTitle]. Holds nothing from the Instance.
class HomeWidgetContent {
  const HomeWidgetContent({required this.actions, required this.openAppTitle});

  final List<AppShortcutItem> actions;
  final String openAppTitle;

  /// The form the Widget reads from the shared storage.
  Map<String, Object> toJson() => {
    'actions': [
      for (final item in actions)
        {
          'id': item.shortcut.type,
          'title': item.title,
          'link': homeWidgetLink(item.shortcut).toString(),
        },
    ],
    'openApp': {'title': openAppTitle, 'link': homeWidgetLink(null).toString()},
  };

  @override
  bool operator ==(Object other) =>
      other is HomeWidgetContent &&
      other.openAppTitle == openAppTitle &&
      listEquals(other.actions, actions);

  @override
  int get hashCode => Object.hash(openAppTitle, Object.hashAll(actions));
}

/// The Widget on the home screen (and the iOS Lock Screen) (device seam).
abstract interface class HomeWidget {
  /// Calls [onLaunch] with each workflow a Widget button asks for, the one
  /// that started the app included. A button that only opens the app calls
  /// nothing. Call once.
  void listen(void Function(AppShortcut shortcut) onLaunch);

  /// Hands [content] to the Widget and asks the system to redraw it.
  Future<void> setContent(HomeWidgetContent content);
}

/// [HomeWidget] over the `paperless_ai/home_widget` channel: a Jetpack
/// Glance widget on Android (MainActivity), a WidgetKit extension on iOS
/// (AppDelegate, through the App Group).
class DeviceHomeWidget implements HomeWidget {
  const DeviceHomeWidget();

  static const _channel = MethodChannel('paperless_ai/home_widget');

  @override
  void listen(void Function(AppShortcut shortcut) onLaunch) {
    void launch(Object? link) {
      final shortcut = link is String ? homeWidgetAction(link) : null;
      if (shortcut != null) onLaunch(shortcut);
    }

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'launch') launch(call.arguments);
    });
    // The link that started the app, held until now.
    unawaited(
      _channel
          .invokeMethod<String>('takeLaunch')
          .then(launch, onError: (Object _) {}),
    );
  }

  @override
  Future<void> setContent(HomeWidgetContent content) async {
    try {
      await _channel.invokeMethod<void>(
        'setContent',
        jsonEncode(content.toJson()),
      );
    } on PlatformException {
      // A Widget that cannot be updated keeps what it showed; the app is
      // not held up by it.
    }
  }
}

/// The app's [HomeWidget]. Override in tests with a fake.
final homeWidgetProvider = Provider<HomeWidget>(
  (ref) => const DeviceHomeWidget(),
);
