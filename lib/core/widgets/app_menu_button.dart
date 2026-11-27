import 'package:material_ui/material_ui.dart';

/// One choice of an [AppMenuButton].
class AppMenuOption<T> {
  const AppMenuOption({required this.value, required this.label});

  final T value;
  final String label;
}

/// An icon button that opens a menu of [options] with the [selected] one
/// checked, for example the sort order of a list.
class AppMenuButton<T> extends StatelessWidget {
  const AppMenuButton({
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
  Widget build(BuildContext context) => PopupMenuButton<T>(
    icon: Icon(icon),
    tooltip: tooltip,
    initialValue: selected,
    onSelected: onSelected,
    itemBuilder: (context) => [
      for (final option in options)
        CheckedPopupMenuItem<T>(
          value: option.value,
          checked: option.value == selected,
          child: Text(option.label),
        ),
    ],
  );
}

/// An icon button that opens a menu of actions, for example what can be
/// done with one item of a list. Unlike [AppMenuButton] nothing is
/// checked: choosing an option runs it.
class AppActionMenuButton<T> extends StatelessWidget {
  const AppActionMenuButton({
    super.key,
    this.icon = Icons.more_vert,
    required this.tooltip,
    required this.options,
    required this.onSelected,
    this.enabled = true,
  });

  final IconData icon;
  final String tooltip;
  final List<AppMenuOption<T>> options;
  final ValueChanged<T> onSelected;

  /// False shows the button disabled, such as while what the actions
  /// need is still loading.
  final bool enabled;

  @override
  Widget build(BuildContext context) => PopupMenuButton<T>(
    icon: Icon(icon),
    tooltip: tooltip,
    enabled: enabled,
    onSelected: onSelected,
    itemBuilder: (context) => [
      for (final option in options)
        PopupMenuItem<T>(value: option.value, child: Text(option.label)),
    ],
  );
}
