import 'package:material_ui/material_ui.dart';

/// Pull to refresh around a scrollable [child].
class AppRefresh extends StatelessWidget {
  const AppRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
    this.edgeOffset = 0,
  });

  final Future<void> Function() onRefresh;
  final Widget child;

  /// Offset from the top edge where the refresh indicator appears (for
  /// example the status bar height when a floating app bar scrolls behind it).
  final double edgeOffset;

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: onRefresh,
    edgeOffset: edgeOffset,
    child: child,
  );
}
