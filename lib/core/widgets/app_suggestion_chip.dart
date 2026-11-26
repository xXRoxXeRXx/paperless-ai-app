import 'package:material_ui/material_ui.dart';

/// A chip that suggests something to do with one tap, such as a question
/// to ask. Feature code uses this wrapper, never Material's chips
/// directly.
class AppSuggestionChip extends StatelessWidget {
  const AppSuggestionChip({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => ActionChip(
    avatar: icon == null ? null : Icon(icon, size: 18),
    label: Text(label),
    onPressed: onPressed,
  );
}
