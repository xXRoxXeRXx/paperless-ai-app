import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// Wraps a list row so an end-to-start swipe (or its screen-reader action)
/// deletes the row after [onDelete] confirms.
class AppSwipeToDelete extends StatelessWidget {
  const AppSwipeToDelete({
    super.key,
    required this.dismissKey,
    required this.actionLabel,
    required this.onDelete,
    this.enabled = true,
    required this.child,
  });

  final Key dismissKey;
  final String actionLabel;
  final Future<bool> Function() onDelete;
  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;

    final colors = Theme.of(context).colorScheme;
    return Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(label: actionLabel): () {
          onDelete();
        },
      },
      child: Dismissible(
        key: dismissKey,
        direction: DismissDirection.endToStart,
        confirmDismiss: (_) => onDelete(),
        background: ColoredBox(
          color: colors.error,
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(
                end: AppSpacingTokens.lg,
              ),
              child: Icon(Icons.delete_outline, color: colors.onError),
            ),
          ),
        ),
        child: child,
      ),
    );
  }
}
