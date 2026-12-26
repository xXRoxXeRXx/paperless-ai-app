import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// A compact Material 3 chip that does something with one tap, such as
/// showing a chat answer's Source. Its [label] stays on one line, ending
/// in an ellipsis beyond [maxWidth]. Feature code uses this wrapper, never
/// Material's chips directly.
class AppActionChip extends StatelessWidget {
  const AppActionChip({
    super.key,
    required this.label,
    required this.onPressed,
    this.leading,
    this.maxWidth = AppSizeTokens.chipMaxWidth,
  });

  final String label;
  final VoidCallback? onPressed;

  /// Shown before the [label], such as a number badge. An icon takes the
  /// accent colour, as Material's chip avatars do.
  final Widget? leading;

  final double maxWidth;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxWidth: maxWidth),
    child: ActionChip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leading case final leading?) ...[
            IconTheme.merge(
              data: IconThemeData(
                color: onPressed == null
                    ? null
                    : Theme.of(context).colorScheme.primary,
              ),
              child: leading,
            ),
            const SizedBox(width: AppSpacingTokens.xs),
          ],
          Flexible(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
      onPressed: onPressed,
    ),
  );
}
