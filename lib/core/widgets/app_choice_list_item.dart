import 'package:material_ui/material_ui.dart';

import 'app_list_item.dart';
import 'app_menu_button.dart';
import 'app_tonal_icon.dart';

/// A list row showing the current [value] of a setting, with a menu to
/// pick another of [choices]. Tapping anywhere on the row opens the menu.
/// A value that is not among the choices, such as one kept by an earlier
/// version of the app, stays pickable.
class AppChoiceListItem<T> extends StatelessWidget {
  const AppChoiceListItem({
    super.key,
    required this.title,
    required this.tooltip,
    required this.choices,
    required this.label,
    required this.value,
    required this.onSelected,
    this.leadingIcon,
    this.leadingIconTone,
    this.enabled = true,
  });

  final String title;

  /// Describes the action that opens the menu (tooltip and semantic hint).
  final String tooltip;
  final List<T> choices;

  /// How a choice reads, in the row and in the menu.
  final String Function(T choice) label;

  /// Null while the value is still being read: the row then shows no value
  /// and no menu.
  final T? value;
  final ValueChanged<T> onSelected;
  final IconData? leadingIcon;

  /// Sets the [leadingIcon] in a filled circle of this tone.
  final AppIconTone? leadingIconTone;

  /// False disables the row and prevents opening the menu, for example while
  /// a form is saving.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final value = this.value;
    final leading = switch ((leadingIcon, leadingIconTone)) {
      (final icon?, final tone?) => AppListLeading.tonalIcon(icon, tone: tone),
      (final icon?, null) => AppListLeading.icon(icon),
      _ => null,
    };
    if (value == null) {
      return AppListItem(leading: leading, title: title, enabled: enabled);
    }
    final options = [
      for (final choice in {...choices, value})
        AppMenuOption(value: choice, label: label(choice)),
    ];
    final selectedIndex = options.indexWhere((o) => o.value == value);
    final currentLabel = label(value);
    return AppMenuAnchor<T>(
      options: options,
      selectedIndex: selectedIndex < 0 ? null : selectedIndex,
      onSelected: onSelected,
      builder: (context, toggle, focusNode) => Semantics(
        container: true,
        button: true,
        enabled: enabled,
        label: title,
        value: currentLabel,
        hint: tooltip,
        onTap: enabled ? toggle : null,
        excludeSemantics: true,
        child: Tooltip(
          message: tooltip,
          child: AppListItem(
            leading: leading,
            title: title,
            subtitle: currentLabel,
            trailing: const AppListTrailing.icon(Icons.expand_more),
            enabled: enabled,
            focusNode: focusNode,
            onTap: enabled ? toggle : null,
          ),
        ),
      ),
    );
  }
}
