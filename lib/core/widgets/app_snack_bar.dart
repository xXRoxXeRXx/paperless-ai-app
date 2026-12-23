import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// How long a snackbar with an action stays at least once another message
/// waits behind it; without one it stays until it is dismissed.
const appSnackBarActionTime = Duration(seconds: 10);

/// Shows a [SnackBar] with [message] and an optional [action] on
/// [messenger]. Does nothing if [messenger] is no longer mounted.
///
/// It answers what the user just did, so it replaces the message shown.
/// A message the user did not just ask for (the outcome of background work,
/// a share, an automatic refresh) sets [waitForCurrent]: it shows after the
/// current message and those already waiting, so it takes away neither an
/// Undo nor another message not read yet. Waiting messages always get their
/// turn: a snackbar with an action makes way after [appSnackBarActionTime].
void showAppSnackBar(
  ScaffoldMessengerState messenger,
  String message, {
  SnackBarAction? action,
  Duration duration = const Duration(seconds: 4),
  bool? showCloseIcon,
  bool waitForCurrent = false,
}) {
  if (!messenger.mounted) return;
  final snackBar = SnackBar(
    content: Text(message),
    action: action,
    duration: duration,
    showCloseIcon: showCloseIcon,
  );
  final queue = _queues[messenger] ??= _SnackBarQueue(messenger);
  waitForCurrent ? queue.add(snackBar) : queue.show(snackBar);
}

/// Removes the message shown on [messenger] and every one waiting.
void clearAppSnackBars(ScaffoldMessengerState messenger) {
  if (!messenger.mounted) return;
  _queues[messenger]?.clear();
  messenger.clearSnackBars();
}

final _queues = Expando<_SnackBarQueue>();

/// The waiting messages of a [ScaffoldMessengerState], kept here because
/// the messenger's own queue cannot replace only the message shown.
class _SnackBarQueue {
  _SnackBarQueue(this._messenger);

  final ScaffoldMessengerState _messenger;
  final List<SnackBar> _waiting = [];
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _current;
  bool _currentStays = false;
  final _shownFor = Stopwatch();
  Timer? _makeWay;

  void add(SnackBar snackBar) {
    if (_current == null) return show(snackBar);
    _waiting.add(snackBar);
    _limitCurrent();
  }

  void show(SnackBar snackBar) {
    _makeWay?.cancel();
    _makeWay = null;
    _messenger.clearSnackBars();
    final shown = _messenger.showSnackBar(snackBar);
    _current = shown;
    _currentStays = snackBar.persist;
    _shownFor
      ..reset()
      ..start();
    unawaited(shown.closed.then((_) => _onClosed(shown)));
    if (_waiting.isNotEmpty) _limitCurrent();
  }

  void clear() {
    _makeWay?.cancel();
    _makeWay = null;
    _waiting.clear();
    _current = null;
  }

  void _onClosed(
    ScaffoldFeatureController<SnackBar, SnackBarClosedReason> closed,
  ) {
    // One that was replaced is no longer the current message.
    if (!identical(_current, closed)) return;
    _makeWay?.cancel();
    _makeWay = null;
    _current = null;
    if (_messenger.mounted && _waiting.isNotEmpty) show(_waiting.removeAt(0));
  }

  /// Closes a message that would stay until dismissed once it had its time.
  void _limitCurrent() {
    if (!_currentStays || _makeWay != null) return;
    final left = appSnackBarActionTime - _shownFor.elapsed;
    _makeWay = Timer(left.isNegative ? Duration.zero : left, () {
      if (_messenger.mounted) _messenger.hideCurrentSnackBar();
    });
  }
}
