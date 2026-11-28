import 'package:material_ui/material_ui.dart';

/// Pull to refresh around a scrollable [child].
class AppRefresh extends StatelessWidget {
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
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: onRefresh,
    edgeOffset: edgeOffset,
    notificationPredicate: enabled
        ? defaultScrollNotificationPredicate
        : (_) => false,
    child: child,
  );
}
