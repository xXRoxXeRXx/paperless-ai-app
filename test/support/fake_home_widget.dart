import 'package:paperless_ai/core/home_widget/home_widget.dart';
import 'package:paperless_ai/core/shortcuts/app_shortcuts.dart';

/// The Widget on the home screen, as the system would keep its content and
/// hand back the links its buttons open (device seam).
class FakeHomeWidget implements HomeWidget {
  /// [launchedWith] stands for the link of the button that started the
  /// app; it is handed out as soon as the app listens.
  FakeHomeWidget({this.launchedWith});

  String? launchedWith;
  void Function(AppShortcut shortcut)? _onLaunch;

  /// What the Widget currently shows; null until the app wrote it.
  HomeWidgetContent? content;

  /// How often the app asked for the Widget to be redrawn.
  int writes = 0;

  /// The titles of the action buttons, in order.
  List<String> get titles => [
    for (final item in content?.actions ?? const <AppShortcutItem>[])
      item.title,
  ];

  /// Simulates the user tapping the Widget button that opens [link], as
  /// the device channel does.
  void tap(String link) {
    final shortcut = homeWidgetAction(link);
    if (shortcut != null) _onLaunch!(shortcut);
  }

  /// Simulates the user tapping the button for [shortcut].
  void tapAction(AppShortcut shortcut) =>
      tap(homeWidgetLink(shortcut).toString());

  @override
  void listen(void Function(AppShortcut shortcut) onLaunch) {
    _onLaunch = onLaunch;
    final initial = launchedWith;
    launchedWith = null;
    if (initial != null) tap(initial);
  }

  @override
  Future<void> setContent(HomeWidgetContent content) async {
    writes++;
    this.content = content;
  }
}
