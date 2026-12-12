import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'app_scroll_edge_fade.dart';

/// One button of an [AppButtonGroup].
class AppButtonGroupOption<T> {
  const AppButtonGroupOption({required this.value, required this.label});

  final T value;
  final String label;
}

/// A Material 3 (Expressive) connected button group with a single
/// selection: toggle buttons side by side, 2dp apart, the group's outer
/// corners full and the corners between buttons small; the selected
/// button turns fully round on `primary` (`AppButtonGroupTokens`).
///
/// Flutter has no button group, so this builds one from filled buttons in
/// the selected state. The buttons share the width by the length of their
/// labels. Where the whole labels do not fit side by side, such as at a
/// large text size, no label is cut off: each button keeps its whole label
/// and the row scrolls sideways, its edge fading where more of it lies
/// beyond, with the selected button scrolled into view. Screen readers
/// hear each button as one checked or unchecked choice of a group.
class AppButtonGroup<T> extends StatelessWidget {
  const AppButtonGroup({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final List<AppButtonGroupOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    // The width each button needs to show its whole label.
    int naturalWidth(String label) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final width = painter.width + 2 * AppButtonGroupTokens.horizontalPadding;
      painter.dispose();
      return width.ceil().clamp(1, 1 << 20);
    }

    final widths = [for (final option in options) naturalWidth(option.label)];
    final needed =
        widths.fold(0, (sum, width) => sum + width) +
        AppButtonGroupTokens.gap * (options.length - 1);

    Widget button(int index, {required bool scrolls}) {
      final option = options[index];
      return _GroupButton(
        label: option.label,
        first: index == 0,
        last: index == options.length - 1,
        selected: option.value == selected,
        revealWhenSelected: scrolls,
        onPressed: () {
          if (option.value != selected) onChanged(option.value);
        },
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (needed <= constraints.maxWidth) {
          return Row(
            spacing: AppButtonGroupTokens.gap,
            children: [
              for (var i = 0; i < options.length; i++)
                Expanded(flex: widths[i], child: button(i, scrolls: false)),
            ],
          );
        }
        return AppScrollEdgeFade(
          builder: (context, controller) => SingleChildScrollView(
            controller: controller,
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: AppButtonGroupTokens.gap,
              children: [
                for (var i = 0; i < options.length; i++)
                  SizedBox(
                    width: widths[i].toDouble(),
                    child: button(i, scrolls: true),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _GroupButton extends StatefulWidget {
  const _GroupButton({
    required this.label,
    required this.first,
    required this.last,
    required this.selected,
    required this.revealWhenSelected,
    required this.onPressed,
  });

  final String label;
  final bool first;
  final bool last;
  final bool selected;

  /// Scrolls the group's row to show this button while it is selected:
  /// the row scrolls when the labels do not fit side by side.
  final bool revealWhenSelected;
  final VoidCallback onPressed;

  @override
  State<_GroupButton> createState() => _GroupButtonState();
}

class _GroupButtonState extends State<_GroupButton> {
  late final _states = WidgetStatesController({
    if (widget.selected) WidgetState.selected,
  });

  @override
  void initState() {
    super.initState();
    _revealIfSelected();
  }

  @override
  void didUpdateWidget(_GroupButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    _states.update(WidgetState.selected, widget.selected);
    if (!oldWidget.selected || !oldWidget.revealWhenSelected) {
      _revealIfSelected();
    }
  }

  /// After the next layout, scrolls the row so this button shows whole.
  void _revealIfSelected() {
    if (!widget.selected || !widget.revealWhenSelected) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.selected || !widget.revealWhenSelected) return;
      // Only the row: the page around the group stays where it is.
      final row = Scrollable.maybeOf(context, axis: Axis.horizontal);
      final box = context.findRenderObject();
      if (row == null || box == null || !box.attached) return;
      row.position.ensureVisible(
        box,
        alignment: 0.5,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : AppMotionTokens.short,
        curve: AppMotionTokens.standard,
      );
    });
  }

  @override
  void dispose() {
    _states.dispose();
    super.dispose();
  }

  /// The group's outer corners are full; where two buttons meet they are
  /// small, smaller still while pressed. The selected button is round.
  OutlinedBorder _shape(Set<WidgetState> states) {
    if (states.contains(WidgetState.selected)) return const StadiumBorder();
    final inner = Radius.circular(
      states.contains(WidgetState.pressed)
          ? AppButtonGroupTokens.pressedInnerRadius
          : AppButtonGroupTokens.innerRadius,
    );
    const outer = Radius.circular(AppButtonGroupTokens.outerRadius);
    final start = widget.first ? outer : inner;
    final end = widget.last ? outer : inner;
    final ltr = Directionality.of(context) == TextDirection.ltr;
    return RoundedRectangleBorder(
      borderRadius: BorderRadius.horizontal(
        left: ltr ? start : end,
        right: ltr ? end : start,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    Color content(Set<WidgetState> states) =>
        states.contains(WidgetState.selected)
        ? scheme.onPrimary
        : scheme.onSurfaceVariant;

    return MergeSemantics(
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: widget.selected,
        child: FilledButton(
          statesController: _states,
          onPressed: widget.onPressed,
          style: ButtonStyle(
            backgroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? scheme.primary
                  : scheme.itemSurface,
            ),
            foregroundColor: WidgetStateProperty.resolveWith(content),
            overlayColor: AppTheme.stateLayerOverlay(content),
            textStyle: WidgetStatePropertyAll(theme.textTheme.labelLarge),
            elevation: const WidgetStatePropertyAll(0),
            minimumSize: const WidgetStatePropertyAll(
              Size(0, AppButtonGroupTokens.height),
            ),
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(
                horizontal: AppButtonGroupTokens.horizontalPadding,
              ),
            ),
            shape: WidgetStateProperty.resolveWith(_shape),
            tapTargetSize: MaterialTapTargetSize.padded,
            visualDensity: VisualDensity.standard,
          ),
          child: Text(
            widget.label,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}
