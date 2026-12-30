import 'package:material_ui/material_ui.dart';

/// Visual weight of an [AppButton], from most to least emphasis.
enum AppButtonStyle { filled, tonal, text }

/// Button. Feature code uses this wrapper, never Material's buttons directly.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.style = AppButtonStyle.filled,
  }) : _leadsOn = false;

  /// A text button that leads on to a full list, such as "See all": its
  /// label a little bolder, with a chevron after it.
  const AppButton.seeAll({
    super.key,
    required this.label,
    required this.onPressed,
  }) : icon = Icons.chevron_right,
       style = AppButtonStyle.text,
       _leadsOn = true;

  final String label;

  /// Null disables the button.
  final VoidCallback? onPressed;
  final IconData? icon;
  final AppButtonStyle style;
  final bool _leadsOn;

  @override
  Widget build(BuildContext context) {
    final text = Text(label);
    final icon = this.icon == null ? null : Icon(this.icon);
    return switch (style) {
      AppButtonStyle.filled => FilledButton.icon(
        onPressed: onPressed,
        icon: icon,
        label: text,
      ),
      AppButtonStyle.tonal => FilledButton.tonalIcon(
        onPressed: onPressed,
        icon: icon,
        label: text,
      ),
      AppButtonStyle.text => TextButton.icon(
        onPressed: onPressed,
        // As the button's own text style, so it keeps the button's colour.
        style: _leadsOn
            ? TextButton.styleFrom(
                textStyle: Theme.of(context).textTheme.labelLargeEmphasized,
              )
            : null,
        icon: icon,
        iconAlignment: _leadsOn ? IconAlignment.end : null,
        label: text,
      ),
    };
  }
}
