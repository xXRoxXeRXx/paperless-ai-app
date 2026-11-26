import 'package:material_ui/material_ui.dart';

import 'app_menu_button.dart';

/// A chip that shows the [selected] option's label and opens a menu of
/// [options] to pick another, for example the Library a list is limited to.
class AppMenuChip<T> extends StatelessWidget {
  const AppMenuChip({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  final IconData icon;
  final String tooltip;
  final List<AppMenuOption<T>> options;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    // The menu picks by index, because it treats a null value as "closed
    // without choosing", and null is a valid option here (for example
    // "all").
    final selectedIndex = options.indexWhere((o) => o.value == selected);
    final label = options[selectedIndex < 0 ? 0 : selectedIndex].label;
    return PopupMenuButton<int>(
      tooltip: tooltip,
      initialValue: selectedIndex < 0 ? null : selectedIndex,
      onSelected: (index) => onSelected(options[index].value),
      itemBuilder: (context) => [
        for (final (index, option) in options.indexed)
          CheckedPopupMenuItem<int>(
            value: index,
            checked: index == selectedIndex,
            child: Text(option.label),
          ),
      ],
      child: Chip(
        avatar: Icon(icon),
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
            const Icon(Icons.arrow_drop_down),
          ],
        ),
      ),
    );
  }
}
