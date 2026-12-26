import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// A chip for an active choice, such as a filter, that the user can
/// remove. Feature code uses this wrapper, never Material's chips
/// directly.
class AppInputChip extends StatelessWidget {
  const AppInputChip({
    super.key,
    required this.label,
    required this.removeTooltip,
    required this.onRemoved,
  });

  final String label;
  final String removeTooltip;
  final VoidCallback onRemoved;

  @override
  Widget build(BuildContext context) => InputChip(
    label: Text(label),
    deleteIcon: const Icon(Icons.close, size: AppSizeTokens.iconSmall),
    deleteIconColor: Theme.of(context).colorScheme.primary,
    deleteButtonTooltipMessage: removeTooltip,
    onDeleted: onRemoved,
  );
}
