import 'package:material_ui/material_ui.dart';

/// A [MaterialPage] for a [Navigator] nested inside another route, such as
/// the opened Document over the list in the Documents tab.
///
/// The back gesture (Android's predictive back, the iOS edge swipe) goes to
/// every page that is the top of its own Navigator, also to one that is
/// hidden: in a tab that is not shown, or under a page, dialog or sheet of
/// an outer Navigator. Such a page would preview and take that back for
/// itself. This page takes the gesture only while its Navigator is what the
/// user sees; otherwise back goes where it would without it.
class AppNestedPage<T> extends Page<T> {
  const AppNestedPage({super.key, required this.child});

  final Widget child;

  @override
  Route<T> createRoute(BuildContext context) => _AppNestedPageRoute<T>(this);
}

class _AppNestedPageRoute<T> extends PageRoute<T>
    with MaterialRouteTransitionMixin<T> {
  _AppNestedPageRoute(AppNestedPage<T> page) : super(settings: page);

  AppNestedPage<T> get _page => settings as AppNestedPage<T>;

  @override
  Widget buildContent(BuildContext context) => _page.child;

  @override
  bool get maintainState => true;

  @override
  bool get fullscreenDialog => false;

  @override
  bool get popGestureEnabled => super.popGestureEnabled && _navigatorIsShown;

  /// Whether every route around this page's Navigator is the top of its
  /// own Navigator, and none of them sits in a hidden tab.
  bool get _navigatorIsShown {
    var context = navigator?.context;
    while (context != null && context.mounted) {
      // Hidden tabs and covered pages run with their tickers off.
      if (!TickerMode.getValuesNotifier(context).value.enabled) return false;
      final route = ModalRoute.of(context);
      if (route == null) return true;
      if (!route.isCurrent) return false;
      context = route.navigator?.context;
    }
    return false;
  }

  @override
  String get debugLabel => '${super.debugLabel}(${_page.name})';
}
