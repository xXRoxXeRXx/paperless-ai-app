import 'package:flutter/material.dart';

/// One option in an [AppSegmentedChoice].
class AppChoiceOption<T> {
  const AppChoiceOption({
    required this.value,
    required this.label,
    this.icon,
  });

  final T value;
  final String label;
  final IconData? icon;
}

/// Single-select segmented control.
///
/// Feature code uses this wrapper, never the underlying component, so the
/// implementation (today Material's [SegmentedButton], later possibly a
/// third-party Expressive widget) can be swapped in one place. All widgets
/// in `lib/core/widgets/` follow this rule.
class AppSegmentedChoice<T> extends StatelessWidget {
  const AppSegmentedChoice({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final List<AppChoiceOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<T>(
      showSelectedIcon: false,
      segments: [
        for (final option in options)
          ButtonSegment<T>(
            value: option.value,
            label: Text(option.label),
            icon: option.icon == null ? null : Icon(option.icon),
          ),
      ],
      selected: {selected},
      onSelectionChanged: (values) => onChanged(values.single),
    );
  }
}
