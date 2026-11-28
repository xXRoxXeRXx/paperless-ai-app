import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// A one-line Material 3 search bar with an optional leading search icon and
/// a clear button. Feature code uses this wrapper, never a raw [TextField] or
/// [SearchBar], for searching.
class AppSearchField extends StatelessWidget {
  const AppSearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.clearTooltip,
    this.onSubmitted,
    this.onCleared,
    this.showLeadingIcon = true,
    this.backgroundColor,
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

  /// Whether to show the leading magnifying-glass icon.
  final bool showLeadingIcon;

  /// Container fill colour. When null, Material 3's `SearchBar` default
  /// (`surfaceContainerHigh`) is used.
  final Color? backgroundColor;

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
        textInputAction: TextInputAction.search,
        onSubmitted: onSubmitted,
        backgroundColor: backgroundColor == null
            ? null
            : WidgetStatePropertyAll(backgroundColor),
        // Flat, as in a Material 3 search app bar: no shadow lifting it
        // off the page.
        elevation: const WidgetStatePropertyAll(0),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: AppSpacingTokens.md),
        ),
        leading: showLeadingIcon ? const Icon(Icons.search) : null,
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
        ],
      ),
    );
  }
}
