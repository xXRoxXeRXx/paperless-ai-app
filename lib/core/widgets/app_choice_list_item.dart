import 'package:material_ui/material_ui.dart';

import 'app_list_item.dart';
import 'app_menu_button.dart';
import 'app_tonal_icon.dart';

/// A list row showing the current [value] of a setting, with a menu to
/// pick another of [choices]. A value that is not among the choices, such
/// as one kept by an earlier version of the app, stays pickable.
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
  });

  final String title;

  /// Names the button that opens the menu.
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

  @override
  Widget build(BuildContext context) {
    final value = this.value;
    final leading = switch ((leadingIcon, leadingIconTone)) {
      (final icon?, final tone?) => AppListLeading.tonalIcon(icon, tone: tone),
      (final icon?, null) => AppListLeading.icon(icon),
      _ => null,
    };
    return AppListItem(
      leading: leading,
      title: title,
      subtitle: value == null ? null : label(value),
      trailing: value == null
          ? null
          : AppListTrailing.widget(
              AppMenuButton<T>(
                icon: Icons.expand_more,
                tooltip: tooltip,
                options: [
                  for (final choice in {...choices, value})
                    AppMenuOption(value: choice, label: label(choice)),
                ],
                selected: value,
                onSelected: onSelected,
              ),
            ),
    );
  }
}
