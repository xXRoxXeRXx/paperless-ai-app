import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// A Material 3 outlined text field for forms such as the connect flow:
/// unfilled, a 1dp border in `outline` (2dp `primary` when focused,
/// `error` on an error), 4dp corners, label, helper and error text below.
/// Feature code uses this wrapper, never Material's [TextField] directly.
class AppOutlinedTextField extends StatelessWidget {
  const AppOutlinedTextField({
    super.key,
    required this.controller,
    required this.label,
    this.fieldKey,
    this.hint,
    this.helper,
    this.error,
    this.monospace = false,
    this.obscureText = false,
    this.autofocus = false,
    this.keyboardType,
    this.textInputAction,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;

  /// Key of the inner [TextField], for finding it in tests.
  final Key? fieldKey;
  final String? hint;
  final String? helper;

  /// Shown in place of the [helper] and colours the field as an error.
  final String? error;

  /// Types the value in Roboto Mono and turns off autocorrect and
  /// suggestions, for technical values such as URLs and keys.
  final bool monospace;

  /// Hides what is typed, for secrets; also turns off personalised
  /// keyboard learning.
  final bool obscureText;
  final bool autofocus;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: const BorderRadius.all(
            Radius.circular(AppShapeTokens.extraSmall),
          ),
          borderSide: BorderSide(color: color, width: width),
        );
    return TextField(
      key: fieldKey,
      controller: controller,
      style: monospace
          ? theme.textTheme.bodyLarge?.copyWith(
              fontFamily: AppTypeTokens.monospaceFamily,
            )
          : null,
      autofocus: autofocus,
      obscureText: obscureText,
      autocorrect: !monospace && !obscureText,
      enableSuggestions: !monospace && !obscureText,
      enableIMEPersonalizedLearning: !obscureText,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helper,
        helperMaxLines: 4,
        errorText: error,
        errorMaxLines: 4,
        filled: false,
        border: border(colors.outline),
        enabledBorder: border(colors.outline),
        focusedBorder: border(colors.primary, 2),
        errorBorder: border(colors.error),
        focusedErrorBorder: border(colors.error, 2),
        disabledBorder: border(colors.onSurface.withValues(alpha: 0.12)),
      ),
    );
  }
}
