import 'package:material_ui/material_ui.dart';

/// A Material 3 filter chip: a choice that is on or off, such as a search
/// mode. While [selected] it shows its [icon] (or the check mark) on the
/// selected container. Feature code uses this wrapper, never Material's
/// chips directly.
class AppFilterChip extends StatelessWidget {
  const AppFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.icon,
  });

  final String label;
  final bool selected;

  /// Null disables the chip.
  final ValueChanged<bool>? onSelected;

  /// Shown before the [label] in place of the check mark.
  final IconData? icon;

  @override
  Widget build(BuildContext context) => FilterChip(
    label: Text(label),
    selected: selected,
    onSelected: onSelected,
    avatar: icon == null ? null : Icon(icon),
    showCheckmark: icon == null,
  );
}
