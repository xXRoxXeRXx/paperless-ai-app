import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// Fades out the side of a sideways-scrolling row where more of it lies
/// beyond the edge, so the user can tell the row goes on. A side with
/// nothing more to show stays sharp. [builder] makes the row's scroll
/// view and must hand it the given controller.
class AppScrollEdgeFade extends StatefulWidget {
  const AppScrollEdgeFade({
    super.key,
    required this.builder,
    this.fadeWidth = AppSpacingTokens.xl,
  });

  final Widget Function(BuildContext context, ScrollController controller)
  builder;

  /// How far in from the edge the fade reaches.
  final double fadeWidth;

  @override
  State<AppScrollEdgeFade> createState() => AppScrollEdgeFadeState();
}

class AppScrollEdgeFadeState extends State<AppScrollEdgeFade> {
  final _controller = ScrollController();
  var _moreBefore = false;
  var _moreAfter = false;

  /// Whether the side the row starts from is faded: it is scrolled on.
  @visibleForTesting
  bool get fadesStart => _moreBefore;

  /// Whether the side the row ends at is faded: more lies beyond it.
  @visibleForTesting
  bool get fadesEnd => _moreAfter;

  @override
  void initState() {
    super.initState();
    // The first layout sends no notification: read the metrics after it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _controller.hasClients) _update(_controller.position);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _update(ScrollMetrics metrics) {
    if (!metrics.hasContentDimensions) return;
    final before = metrics.extentBefore > 0;
    final after = metrics.extentAfter > 0;
    if (before == _moreBefore && after == _moreAfter) return;
    setState(() {
      _moreBefore = before;
      _moreAfter = after;
    });
  }

  bool _onNotification(Notification notification) {
    switch (notification) {
      case ScrollMetricsNotification(:final metrics):
      case ScrollNotification(:final metrics):
        if (metrics.axis == Axis.horizontal) _update(metrics);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final fadeLeft = rtl ? _moreAfter : _moreBefore;
    final fadeRight = rtl ? _moreBefore : _moreAfter;
    // The mask stays even with nothing to fade, so the scroll view under
    // it keeps its place in the tree, and with it its scroll position.
    final child = ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) {
        final edge = bounds.width == 0
            ? 0.0
            : (widget.fadeWidth / bounds.width).clamp(0.0, 0.5);
        const clear = Color(0x00000000);
        const solid = Color(0xFF000000);
        return LinearGradient(
          colors: [
            fadeLeft ? clear : solid,
            solid,
            solid,
            fadeRight ? clear : solid,
          ],
          stops: [0, edge, 1 - edge, 1],
        ).createShader(bounds);
      },
      child: widget.builder(context, _controller),
    );
    return NotificationListener<Notification>(
      onNotification: _onNotification,
      child: child,
    );
  }
}
