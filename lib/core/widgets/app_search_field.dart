import 'dart:ui' show SemanticsInputType;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// A one-line Material 3 search bar with an optional leading icon and a clear
/// button. Feature code uses this wrapper, never a raw [TextField] or
/// [SearchBar], for searching.
class AppSearchField extends StatelessWidget {
  AppSearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.clearTooltip,
    this.onSubmitted,
    this.onCleared,
    this.backgroundColor,
    this.leading,
    this.showLeadingIcon = true,
    this.trailing = const [],
    this.textAlign = TextAlign.start,
    this.autoFocus = false,
    this.focusNode,
  }) : assert(
         textAlign == TextAlign.start || (leading == null && trailing.isEmpty),
         'leading and trailing are only supported with TextAlign.start',
       );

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

  /// Whether to show the default leading search icon when [leading] is null.
  final bool showLeadingIcon;

  /// Optional trailing actions shown after the clear button.
  final List<Widget> trailing;

  /// Horizontal alignment of the hint and input text.
  final TextAlign textAlign;

  /// Whether the field requests keyboard focus when first built.
  final bool autoFocus;

  /// Lets the owner move the keyboard focus to the field.
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effectiveBackground =
        backgroundColor ?? theme.colorScheme.inputPillSurface;
    // The app's input theme outlines text fields; a search bar is
    // a plain pill, so its inner field must not inherit that.
    if (textAlign != TextAlign.start) {
      return Theme(
        data: theme.copyWith(
          inputDecorationTheme: const InputDecorationThemeData(),
        ),
        child: _CenteredSearchBar(
          controller: controller,
          focusNode: focusNode,
          hint: hint,
          clearTooltip: clearTooltip,
          onSubmitted: onSubmitted,
          onCleared: onCleared,
          backgroundColor: effectiveBackground,
          textAlign: textAlign,
          autoFocus: autoFocus,
        ),
      );
    }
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
        backgroundColor: WidgetStatePropertyAll(effectiveBackground),
        // Flat, as in a Material 3 search app bar: no shadow lifting it
        // off the page.
        elevation: const WidgetStatePropertyAll(0),
        padding: WidgetStatePropertyAll(
          EdgeInsetsDirectional.only(
            start: leading != null ? AppSpacingTokens.xs : AppSpacingTokens.md,
            end: AppSpacingTokens.md,
          ),
        ),
        leading: leading ?? (showLeadingIcon ? const Icon(Icons.search) : null),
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

/// Material 3 search pill that supports custom [TextAlign] (such as
/// [TextAlign.center]) without leading or trailing icons inside the pill.
class _CenteredSearchBar extends StatefulWidget {
  const _CenteredSearchBar({
    required this.controller,
    required this.hint,
    required this.clearTooltip,
    required this.backgroundColor,
    required this.textAlign,
    required this.autoFocus,
    this.focusNode,
    this.onSubmitted,
    this.onCleared,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String hint;
  final String clearTooltip;
  final Color backgroundColor;
  final TextAlign textAlign;
  final bool autoFocus;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onCleared;

  @override
  State<_CenteredSearchBar> createState() => _CenteredSearchBarState();
}

class _CenteredSearchBarState extends State<_CenteredSearchBar> {
  FocusNode? _internalFocusNode;

  FocusNode get _effectiveFocusNode =>
      widget.focusNode ?? (_internalFocusNode ??= FocusNode());

  @override
  void didUpdateWidget(_CenteredSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusNode != null && _internalFocusNode != null) {
      _internalFocusNode!.dispose();
      _internalFocusNode = null;
    }
  }

  @override
  void dispose() {
    _internalFocusNode?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textStyle = theme.textTheme.bodyLarge?.copyWith(
      color: colors.onSurface,
    );
    final hintStyle = theme.textTheme.bodyLarge?.copyWith(
      color: colors.onSurfaceVariant,
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizeTokens.searchBar),
      child: Material(
        elevation: 0,
        color: widget.backgroundColor,
        shape: const StadiumBorder(),
        child: InkWell(
          canRequestFocus: false,
          excludeFromSemantics: true,
          customBorder: const StadiumBorder(),
          onTap: () {
            if (!_effectiveFocusNode.hasFocus) {
              _effectiveFocusNode.requestFocus();
            }
          },
          child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: widget.controller,
            builder: (context, value, _) {
              final hasText = value.text.isNotEmpty;
              return Stack(
                alignment: Alignment.center,
                children: [
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: hasText
                          ? AppSpacingTokens.xxl
                          : AppSpacingTokens.md,
                    ),
                    child: Semantics(
                      inputType: SemanticsInputType.search,
                      child: TextField(
                        controller: widget.controller,
                        focusNode: _effectiveFocusNode,
                        autofocus: widget.autoFocus,
                        textAlign: widget.textAlign,
                        textInputAction: TextInputAction.search,
                        onSubmitted: widget.onSubmitted,
                        style: textStyle,
                        decoration: InputDecoration(
                          hintText: widget.hint,
                          hintStyle: hintStyle,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                          isDense: true,
                        ),
                      ),
                    ),
                  ),
                  if (hasText)
                    PositionedDirectional(
                      end: AppSpacingTokens.xs,
                      child: IconButton(
                        icon: const Icon(Icons.close),
                        color: colors.onSurfaceVariant,
                        tooltip: widget.clearTooltip,
                        onPressed: () {
                          widget.controller.clear();
                          widget.onCleared?.call();
                        },
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
