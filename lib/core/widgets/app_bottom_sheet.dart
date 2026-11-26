import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// Shows [builder]'s content in a modal sheet from the bottom that can
/// grow to most of the screen and scrolls. Feature code uses this, never
/// Material's sheet functions directly.
Future<void> showAppBottomSheet(
  BuildContext context, {
  required Widget Function(BuildContext context, ScrollController scroll)
  builder,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (context) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: 0.75,
    minChildSize: 0.4,
    maxChildSize: 1,
    builder: (context, scroll) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacingTokens.sm),
      child: builder(context, scroll),
    ),
  ),
);
