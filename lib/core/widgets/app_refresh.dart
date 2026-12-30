import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import 'app_loading_indicator.dart';

/// Pull to refresh around a scrollable [child], with the contained loading
/// indicator of Material 3 Expressive: it comes down with the pull, morphing
/// on the way, and keeps moving while [onRefresh] runs.
///
/// The gesture is Material's [RefreshIndicator]'s, which cannot show another
/// indicator; so it shows none and this draws it, after Compose's
/// `PullToRefreshDefaults.LoadingIndicator`.
class AppRefresh extends StatefulWidget {
  const AppRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
    this.edgeOffset = 0,
    this.enabled = true,
  });

  final Future<void> Function() onRefresh;
  final Widget child;

  /// Offset from the top edge where the refresh indicator appears (for
  /// example the status bar height when a floating app bar scrolls behind it).
  final double edgeOffset;

  /// Whether pulling down triggers a refresh. Keeps the widget tree intact
  /// when disabled so scroll position is preserved.
  final bool enabled;

  @override
  State<AppRefresh> createState() => _AppRefreshState();
}

class _AppRefreshState extends State<AppRefresh>
    with SingleTickerProviderStateMixin {
  /// The share of the viewport's height to pull before letting go refreshes:
  /// where [RefreshIndicator] arms (a quarter of the height, over 1.5).
  static const _armingShare = 0.25 / 1.5;

  /// How far the list is pulled: 1 is where letting go refreshes, and where
  /// the indicator rests while refreshing.
  late final _pull = AnimationController.unbounded(vsync: this);

  /// What [RefreshIndicator] last reported; null while there is nothing to
  /// show.
  RefreshIndicatorStatus? _status;

  /// How far the list is pulled, in dp.
  double _distance = 0;

  /// How far the indicator was turned by a pull beyond 1 when it was let go,
  /// kept while refreshing so it does not jump.
  double _turn = 0;

  bool get _following =>
      _status == RefreshIndicatorStatus.drag ||
      _status == RefreshIndicatorStatus.armed;

  bool get _refreshing =>
      _status == RefreshIndicatorStatus.snap ||
      _status == RefreshIndicatorStatus.refresh ||
      _status == RefreshIndicatorStatus.done;

  @override
  void dispose() {
    _pull.dispose();
    super.dispose();
  }

  bool _handleScroll(ScrollNotification notification) {
    if (!_following || notification.depth != 0) return false;
    final (moved, dragged) = switch (notification) {
      ScrollUpdateNotification(:final scrollDelta, :final dragDetails) => (
        scrollDelta ?? 0,
        dragDetails != null,
      ),
      OverscrollNotification(:final overscroll, :final dragDetails) => (
        overscroll,
        dragDetails != null,
      ),
      _ => (0.0, false),
    };
    if (moved == 0) return false;
    _distance -= moved;
    final pull = math.max(
      0.0,
      _distance / (notification.metrics.viewportDimension * _armingShare),
    );
    // Let go beyond 1, the list springs back while the refresh begins.
    _pull.value = _status == RefreshIndicatorStatus.armed && !dragged
        ? math.max(pull, 1)
        : pull;
    return false;
  }

  void _handleStatus(RefreshIndicatorStatus? status) {
    switch (status) {
      case RefreshIndicatorStatus.drag when !_following:
        _distance = 0;
        _turn = 0;
        _pull.value = 0;
      case RefreshIndicatorStatus.snap:
        _turn = _turnAt(_pull.value);
        _settle(1);
      case RefreshIndicatorStatus.canceled || RefreshIndicatorStatus.done:
        _settle(0).whenComplete(() {
          if (mounted && _status == status) setState(() => _status = null);
        });
      default:
        break;
    }
    setState(() => _status = status);
  }

  TickerFuture _settle(double pull) => _pull.animateTo(
    pull,
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppMotionTokens.short,
    curve: Easing.standard,
  );

  /// Beyond 1 the shape has no further to morph, so it turns to show that
  /// the pull still counts.
  static double _turnAt(double pull) => -math.max(0.0, pull - 1) * math.pi;

  /// Where the lower edge of the indicator is at [pull]: up to 1 it follows,
  /// beyond that it falls behind more and more.
  static double _bottomAt(double pull) {
    final beyond = (pull - 1).clamp(0.0, 2.0);
    return AppRefreshTokens.distance *
        (math.min(pull, 1) + beyond - beyond * beyond / 4);
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      RefreshIndicator.noSpinner(
        onRefresh: widget.onRefresh,
        onStatusChange: _handleStatus,
        notificationPredicate: widget.enabled
            ? defaultScrollNotificationPredicate
            : (_) => false,
        child: NotificationListener<ScrollNotification>(
          onNotification: _handleScroll,
          child: widget.child,
        ),
      ),
      if (_status != null)
        Positioned(
          top: widget.edgeOffset,
          left: 0,
          right: 0,
          height: 2 * AppRefreshTokens.distance,
          child: IgnorePointer(
            // It comes out from under the edge.
            child: ClipRect(
              child: AnimatedBuilder(
                animation: _pull,
                builder: (context, _) => Align(
                  alignment: Alignment.topCenter,
                  child: Transform.translate(
                    offset: Offset(
                      0,
                      _bottomAt(_pull.value) - AppRefreshTokens.indicator,
                    ),
                    child: Transform.rotate(
                      angle: _refreshing ? _turn : _turnAt(_pull.value),
                      child: AppLoadingIndicator.contained(
                        value: _refreshing ? null : _pull.value,
                        label: MaterialLocalizations.of(context)
                            .refreshIndicatorSemanticLabel,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
