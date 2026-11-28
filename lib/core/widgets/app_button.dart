import 'package:material_ui/material_ui.dart';

/// Visual weight of an [AppButton], from most to least emphasis.
enum AppButtonStyle { filled, tonal, text }

/// Button. Feature code uses this wrapper, never Material's buttons
/// directly (see `app_segmented_choice.dart` for the rule).
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.style = AppButtonStyle.filled,
    this.destructive = false,
  });

  final String label;

  /// Null disables the button.
  final VoidCallback? onPressed;
  final IconData? icon;
  final AppButtonStyle style;

  /// Styles a filled button in the theme's error colors for destructive
  /// confirmations.
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final text = Text(label);
    final icon = this.icon == null ? null : Icon(this.icon);
    final colors = Theme.of(context).colorScheme;
    return switch (style) {
      AppButtonStyle.filled => FilledButton.icon(
        onPressed: onPressed,
        icon: icon,
        label: text,
        style: destructive
            ? FilledButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: colors.onError,
              )
            : null,
      ),
      AppButtonStyle.tonal => FilledButton.tonalIcon(
        onPressed: onPressed,
        icon: icon,
        label: text,
      ),
      AppButtonStyle.text => TextButton.icon(
        onPressed: onPressed,
        icon: icon,
        label: text,
      ),
    };
  }
}
