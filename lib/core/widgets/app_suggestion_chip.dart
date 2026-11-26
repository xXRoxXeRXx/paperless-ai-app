import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// A chip that suggests something to do with one tap, such as a question
/// to ask, marked with a sparkle. Feature code uses this wrapper, never
/// Material's chips directly.
class AppSuggestionChip extends StatelessWidget {
  const AppSuggestionChip({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => ActionChip(
    avatar: const Icon(
      Icons.auto_awesome_outlined,
      size: AppSizeTokens.iconSmall,
    ),
    label: Text(label),
    onPressed: onPressed,
  );
}
