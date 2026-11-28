import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// One option of a menu ([AppMenuButton], [AppActionMenuButton],
/// `AppMenuChip`).
class AppMenuOption<T> {
  const AppMenuOption({
    required this.value,
    required this.label,
    this.icon,
    this.destructive = false,
    this.enabled = true,
  });

  final T value;
  final String label;

  /// The item's leading icon. Action menus give every option one; choice
  /// menus usually none, since the chosen option leads with a check.
  final IconData? icon;

  /// Styles the item in the theme's error color for destructive actions
  /// such as deleting a Document.
  final bool destructive;

  /// False disables this single item while keeping other menu items usable.
  final bool enabled;
}

/// An icon button that opens a menu of [options] with the [selected] one
/// marked, for example the sort order of a list.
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
  Widget build(BuildContext context) {
    final index = options.indexWhere((o) => o.value == selected);
    return AppMenuAnchor<T>(
      options: options,
      selectedIndex: index < 0 ? null : index,
      onSelected: onSelected,
      builder: (context, toggle, focusNode) => IconButton(
        focusNode: focusNode,
        icon: Icon(icon),
        tooltip: tooltip,
        onPressed: toggle,
      ),
    );
  }
}

/// An icon button that opens a menu of actions, for example what can be
/// done with one item of a list. Unlike [AppMenuButton] nothing is
/// marked: choosing an option runs it.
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
  Widget build(BuildContext context) => AppMenuAnchor<T>(
    options: options,
    onSelected: onSelected,
    builder: (context, toggle, focusNode) => IconButton(
      focusNode: focusNode,
      icon: Icon(icon),
      tooltip: tooltip,
      onPressed: enabled ? toggle : null,
    ),
  );
}

/// Builds the control that opens the menu: [toggle] opens or closes it,
/// and [focusNode] goes to that control so the keyboard can move from it
/// into the menu.
typedef AppMenuAnchorBuilder = Widget Function(
  BuildContext context,
  VoidCallback toggle,
  FocusNode focusNode,
);

/// The Material 3 menu behind [AppMenuButton], [AppActionMenuButton] and
/// `AppMenuChip`: a `MenuAnchor` of `MenuItemButton`s, styled by the
/// theme's menu themes (`docs/design.md`, Menus). Feature code uses those
/// wrappers rather than this.
class AppMenuAnchor<T> extends StatefulWidget {
  const AppMenuAnchor({
    super.key,
    required this.options,
    required this.onSelected,
    required this.builder,
    this.selectedIndex,
  });

  final List<AppMenuOption<T>> options;
  final ValueChanged<T> onSelected;
  final AppMenuAnchorBuilder builder;

  /// The index of the chosen option of a choice menu, shown as the
  /// selected item. Null for an action menu, or when no option is chosen.
  final int? selectedIndex;

  @override
  State<AppMenuAnchor<T>> createState() => _AppMenuAnchorState<T>();
}

class _AppMenuAnchorState<T> extends State<AppMenuAnchor<T>> {
  final _controller = MenuController();
  final _focusNode = FocusNode(debugLabel: 'AppMenuAnchor');

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _toggle() =>
      _controller.isOpen ? _controller.close() : _controller.open();

  @override
  Widget build(BuildContext context) {
    final choice = widget.selectedIndex != null;
    return MenuAnchor(
      controller: _controller,
      childFocusNode: _focusNode,
      menuChildren: [
        for (final (index, option) in widget.options.indexed)
          _AppMenuItem(
            option: option,
            choice: choice,
            selected: index == widget.selectedIndex,
            onPressed: () => widget.onSelected(option.value),
          ),
      ],
      builder: (context, controller, _) =>
          widget.builder(context, _toggle, _focusNode),
    );
  }
}

/// One item: the option's icon (or a check on the selected item of a
/// choice menu), then its label. The selected item carries
/// [WidgetState.selected], which the theme's menu item style shows.
class _AppMenuItem extends StatefulWidget {
  const _AppMenuItem({
    required this.option,
    required this.choice,
    required this.selected,
    required this.onPressed,
  });

  final AppMenuOption<Object?> option;

  /// Whether the item is an option of a choice menu, which screen readers
  /// announce as checked or not.
  final bool choice;
  final bool selected;
  final VoidCallback onPressed;

  @override
  State<_AppMenuItem> createState() => _AppMenuItemState();
}

class _AppMenuItemState extends State<_AppMenuItem> {
  late final _states = WidgetStatesController({
    if (widget.selected) WidgetState.selected,
  });

  @override
  void didUpdateWidget(_AppMenuItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    _states.update(WidgetState.selected, widget.selected);
  }

  @override
  void dispose() {
    _states.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final icon = widget.option.icon ?? (widget.selected ? Icons.check : null);
    final destructiveColor = widget.option.destructive && widget.option.enabled
        ? Theme.of(context).colorScheme.error
        : null;
    Widget label = Text(
      widget.option.label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: destructiveColor == null
          ? null
          : TextStyle(color: destructiveColor),
    );
    if (widget.choice) {
      label = Semantics(
        checked: widget.selected,
        inMutuallyExclusiveGroup: true,
        child: label,
      );
    }
    return MenuItemButton(
      statesController: _states,
      onPressed: widget.option.enabled ? widget.onPressed : null,
      // The label is bounded by the item's maximum width and ends in an
      // ellipsis instead of overflowing.
      overflowAxis: Axis.vertical,
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, color: destructiveColor),
            const SizedBox(width: AppMenuTokens.iconGap),
          ],
          Flexible(child: label),
        ],
      ),
    );
  }
}
