import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// A Material 3 outlined text field for forms such as the connect flow,
/// with label, helper and error text below. The outline itself comes from
/// the app's input theme (`app_theme.dart`). Feature code uses this
/// wrapper, never Material's [TextField] directly.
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
    this.autocorrect,
    this.enabled = true,
    this.autofillHints,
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

  /// Overrides autocorrect (defaults to off for [monospace] and [obscureText]).
  final bool? autocorrect;
  final bool enabled;
  final Iterable<String>? autofillHints;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final useAutocorrect = autocorrect ?? (!monospace && !obscureText);
    return TextField(
      key: fieldKey,
      controller: controller,
      enabled: enabled,
      style: monospace
          ? theme.textTheme.bodyLarge?.copyWith(
              fontFamily: AppTypeTokens.monospaceFamily,
            )
          : null,
      autofocus: autofocus,
      obscureText: obscureText,
      autocorrect: useAutocorrect,
      enableSuggestions: useAutocorrect,
      enableIMEPersonalizedLearning: !obscureText,
      autofillHints: autofillHints,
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
      ),
    );
  }
}
