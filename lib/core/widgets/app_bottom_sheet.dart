import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// Shows [builder]'s content in a modal bottom sheet sized to its content
/// (up to the available screen height, scrolling if needed). It stays
/// above the keyboard.
Future<void> showCompactAppBottomSheet(
  BuildContext context, {
  required WidgetBuilder builder,
}) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (context) => _AboveKeyboard(
    child: SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: AppSpacingTokens.lg),
        child: builder(context),
      ),
    ),
  ),
);

/// Shows [builder]'s content in a modal sheet from the bottom that can
/// grow to most of the screen and scrolls. It opens at [initialSize], a
/// share of the screen height, and completes with what the sheet was
/// closed with (null when dismissed). It stays above the keyboard and the
/// system navigation bar, so fields and pinned actions are not covered.
/// Feature code uses this, never Material's sheet functions directly.
Future<T?> showAppBottomSheet<T>(
  BuildContext context, {
  required Widget Function(BuildContext context, ScrollController scroll)
  builder,
  double initialSize = 0.75,
}) => showModalBottomSheet<T>(
  context: context,
  // Above the App Shell's navigation bar, not inside the tab.
  useRootNavigator: true,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (context) => _AboveKeyboard(
    child: DraggableScrollableSheet(
      expand: false,
      initialChildSize: initialSize,
      minChildSize: 0.4,
      maxChildSize: 1,
      // Material's useSafeArea leaves the bottom to the content.
      builder: (context, scroll) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.only(bottom: AppSpacingTokens.sm),
          child: builder(context, scroll),
        ),
      ),
    ),
  ),
);

/// Lifts a sheet's content above the keyboard: the sheet spans the whole
/// height below the keyboard, which would otherwise cover its bottom.
class _AboveKeyboard extends StatelessWidget {
  const _AboveKeyboard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: child,
  );
}
