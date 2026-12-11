import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import '../theme/app_tokens.dart';
import 'app_icon_button.dart';

/// A Material 3 outlined text field for forms such as the connect flow,
/// with label, helper and error text below. The outline itself comes from
/// the app's input theme (`app_theme.dart`). Feature code uses this
/// wrapper, never Material's [TextField] directly.
class AppOutlinedTextField extends StatefulWidget {
  const AppOutlinedTextField({
    super.key,
    required this.controller,
    required this.label,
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
    this.minLines,
    this.maxLines = 1,
    this.maxLength,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final String? helper;

  /// Shown in place of the [helper] and colours the field as an error.
  final String? error;

  /// Types the value in Roboto Mono and turns off autocorrect and
  /// suggestions, for technical values such as URLs and keys.
  final bool monospace;

  /// Hides what is typed, for secrets; adds a trailing visibility toggle
  /// and keeps autocorrect and personalised keyboard learning off.
  final bool obscureText;
  final bool autofocus;

  /// Overrides autocorrect (defaults to off for [monospace] and [obscureText]).
  final bool? autocorrect;
  final bool enabled;
  final Iterable<String>? autofillHints;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final int? minLines;
  final int? maxLines;
  final int? maxLength;

  /// Called when the user changes the text.
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  State<AppOutlinedTextField> createState() => _AppOutlinedTextFieldState();
}

class _AppOutlinedTextFieldState extends State<AppOutlinedTextField> {
  late bool _obscured = widget.obscureText;

  @override
  void didUpdateWidget(AppOutlinedTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.obscureText != widget.obscureText) {
      _obscured = widget.obscureText;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final useAutocorrect =
        widget.autocorrect ?? (!widget.monospace && !widget.obscureText);
    Widget? suffixIcon;
    if (widget.obscureText) {
      final l10n = AppLocalizations.of(context);
      suffixIcon = AppIconButton(
        icon: _obscured
            ? Icons.visibility_outlined
            : Icons.visibility_off_outlined,
        tooltip: _obscured
            ? l10n.connectPasswordShow
            : l10n.connectPasswordHide,
        onPressed: widget.enabled
            ? () => setState(() => _obscured = !_obscured)
            : null,
      );
    }

    return TextField(
      controller: widget.controller,
      enabled: widget.enabled,
      style: widget.monospace
          ? theme.textTheme.bodyLarge?.copyWith(
              fontFamily: AppTypeTokens.monospaceFamily,
            )
          : null,
      autofocus: widget.autofocus,
      obscureText: widget.obscureText && _obscured,
      autocorrect: useAutocorrect,
      enableSuggestions: useAutocorrect,
      enableIMEPersonalizedLearning: !widget.obscureText,
      autofillHints: widget.autofillHints,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      minLines: widget.obscureText ? 1 : widget.minLines,
      maxLines: widget.obscureText ? 1 : widget.maxLines,
      maxLength: widget.maxLength,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint,
        helperText: widget.helper,
        helperMaxLines: 4,
        errorText: widget.error,
        errorMaxLines: 4,
        suffixIcon: suffixIcon,
      ),
    );
  }
}
