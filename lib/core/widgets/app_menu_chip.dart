import 'package:material_ui/material_ui.dart';

import 'app_menu_button.dart';

/// A Material 3 filter chip with a dropdown: it shows the [selected]
/// option's label and a trailing dropdown arrow, and opens a menu of
/// [options] to pick another, for example the Library a list is limited
/// to. The first option is the unfiltered one (such as "All Libraries");
/// any other choice is a filter in effect, so the chip shows selected.
class AppMenuChip<T> extends StatelessWidget {
  AppMenuChip({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.enabled = true,
  }) : assert(options.isNotEmpty, 'AppMenuChip requires at least one option');

  final IconData icon;
  final String tooltip;
  final List<AppMenuOption<T>> options;
  final T selected;
  final ValueChanged<T> onSelected;

  /// False shows the chip disabled, such as while something else decides
  /// the list.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final selectedIndex = options.indexWhere((o) => o.value == selected);
    final label = options[selectedIndex < 0 ? 0 : selectedIndex].label;
    return AppMenuAnchor<T>(
      options: options,
      selectedIndex: selectedIndex < 0 ? null : selectedIndex,
      onSelected: onSelected,
      builder: (context, toggle, focusNode) => FilterChip(
        focusNode: focusNode,
        tooltip: tooltip,
        selected: selectedIndex > 0,
        showCheckmark: false,
        onSelected: enabled ? (_) => toggle() : null,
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
