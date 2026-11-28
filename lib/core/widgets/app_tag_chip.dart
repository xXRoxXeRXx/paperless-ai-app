import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// A Document's tag as a Material 3 chip that only shows, such as on the
/// Document details: the tag's name, after a dot in its own [color] when
/// it has one. Lists carry no chips; the details are where tag colours
/// belong. Feature code uses this wrapper, never Material's chips
/// directly.
class AppTagChip extends StatelessWidget {
  const AppTagChip({
    super.key,
    required this.label,
    this.color,
    this.maxWidth = AppSizeTokens.chipMaxWidth,
  });

  final String label;

  /// The tag's own colour; null shows no dot.
  final Color? color;

  final double maxWidth;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxWidth: maxWidth),
    child: Chip(
      avatar: color == null
          ? null
          : ExcludeSemantics(
              child: DecoratedBox(
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                child: const SizedBox.square(
                  dimension: AppSizeTokens.iconSmall,
                ),
              ),
            ),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    ),
  );
}
