import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// A one-line Material 3 search bar with a leading search icon and a clear
/// button. Feature code uses this wrapper, never a raw [TextField] or
/// [SearchBar], for searching.
class AppSearchField extends StatelessWidget {
  const AppSearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.clearTooltip,
    this.onSubmitted,
    this.onCleared,
    this.backgroundColor,
    this.leading,
    this.trailing = const [],
    this.autoFocus = false,
    this.focusNode,
  });

  final TextEditingController controller;
  final String hint;
  final String clearTooltip;

  /// The user pressed search on the keyboard. Null for a field that
  /// filters as the user types, by listening to the [controller].
  final ValueChanged<String>? onSubmitted;

  /// The user tapped the clear button; the text is already empty. Null
  /// when clearing only empties the field.
  final VoidCallback? onCleared;

  /// Container fill colour. When null, [AppSurfaceRoles.inputPillSurface] is
  /// used (`surfaceContainerLowest` in light mode, `surfaceContainerHigh` in
  /// dark mode).
  final Color? backgroundColor;

  /// Optional leading widget replacing the default search icon (for example
  /// a menu button opening the modal navigation rail).
  final Widget? leading;

  /// Optional trailing actions shown after the clear button.
  final List<Widget> trailing;

  /// Whether the field requests keyboard focus when first built.
  final bool autoFocus;

  /// Lets the owner move the keyboard focus to the field.
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // The app's input theme outlines text fields; a search bar is
    // a plain pill, so its inner field must not inherit that.
    return Theme(
      data: theme.copyWith(
        inputDecorationTheme: const InputDecorationThemeData(),
      ),
      child: SearchBar(
        controller: controller,
        hintText: hint,
        autoFocus: autoFocus,
        focusNode: focusNode,
        textInputAction: TextInputAction.search,
        onSubmitted: onSubmitted,
        backgroundColor: WidgetStatePropertyAll(
          backgroundColor ?? theme.colorScheme.inputPillSurface,
        ),
        // Flat, as in a Material 3 search app bar: no shadow lifting it
        // off the page.
        elevation: const WidgetStatePropertyAll(0),
        padding: WidgetStatePropertyAll(
          EdgeInsetsDirectional.only(
            start: leading != null ? AppSpacingTokens.xs : AppSpacingTokens.md,
            end: AppSpacingTokens.md,
          ),
        ),
        leading: leading ?? const Icon(Icons.search),
        trailing: [
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) => value.text.isEmpty
                ? const SizedBox.shrink()
                : IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: clearTooltip,
                    onPressed: () {
                      controller.clear();
                      onCleared?.call();
                    },
                  ),
          ),
          ...trailing,
        ],
      ),
    );
  }
}
