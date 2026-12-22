import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'app_icon_button.dart';

/// A multi-line message box in a flat pill on the high surface container,
/// shaped like the search bar, with a filled send button inside it that
/// turns into a tonal stop button while [busy]. Grows up to five lines,
/// but no taller than a third of the screen above the keyboard, and then
/// scrolls inside, so the conversation and the button stay in view. Its
/// corners stay as round as a one-line pill's, so a taller field clips
/// neither its text nor the button. Feature code uses this wrapper, never a raw [TextField], for writing
/// messages.
class AppMessageField extends StatefulWidget {
  const AppMessageField({
    super.key,
    required this.hint,
    required this.sendTooltip,
    required this.stopTooltip,
    required this.busy,
    required this.onSend,
    required this.onStop,
    this.maxLength,
    this.tooLongText,
  });

  final String hint;
  final String sendTooltip;
  final String stopTooltip;

  /// A reply is arriving: the button stops it instead of sending.
  final bool busy;

  /// The user sent [text] (never blank). The field is cleared.
  final ValueChanged<String> onSend;

  /// The user tapped stop while [busy].
  final VoidCallback onStop;

  /// How many characters a message may have. A longer one cannot be sent and
  /// stays in the field, with [tooLongText] of its length under the pill.
  final int? maxLength;
  final String Function(int length)? tooLongText;

  @override
  State<AppMessageField> createState() => _AppMessageFieldState();
}

class _AppMessageFieldState extends State<AppMessageField>
    with WidgetsBindingObserver {
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  /// The keyboard opened, closed or changed height: the field's greatest
  /// height follows it.
  @override
  void didChangeMetrics() => setState(() {});

  /// The length of [text] as it would be sent, when that is too long.
  int? _excessLength(String text) {
    final length = text.trim().runes.length;
    return length > (widget.maxLength ?? length) ? length : null;
  }

  void _send() {
    final text = _controller.text.trim();
    if (text.isEmpty || widget.busy || _excessLength(text) != null) return;
    _controller.clear();
    widget.onSend(text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // The view's own metrics: a Scaffold takes the keyboard out of its
    // body's MediaQuery, so the field would not see it there.
    final media = MediaQueryData.fromView(View.of(context));
    final visibleHeight =
        media.size.height - media.viewInsets.bottom - media.padding.vertical;
    final maxHeight = math.max(AppSizeTokens.searchBar, visibleHeight / 3);
    // The app's input theme outlines text fields; inside the pill
    // the field must stay plain, as in the search bar.
    final pill = Theme(
      data: theme.copyWith(
        inputDecorationTheme: const InputDecorationThemeData(),
      ),
      child: Material(
        color: theme.colorScheme.inputPillSurface,
        // A stadium's corners grow with its height and would cut into the
        // text and hide the button of a field several lines tall.
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.extraLarge),
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: AppSizeTokens.searchBar,
            maxHeight: maxHeight,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                // The padding belongs to the field, so the whole pill
                // beside the button is its touch target (at least 48dp),
                // not only the line of text.
                child: TextField(
                  controller: _controller,
                  minLines: 1,
                  maxLines: 5,
                  style: theme.textTheme.bodyLarge,
                  textInputAction: TextInputAction.send,
                  textCapitalization: TextCapitalization.sentences,
                  onSubmitted: (_) => _send(),
                  decoration:
                      InputDecoration.collapsed(
                        hintText: widget.hint,
                        hintStyle: theme.textTheme.bodyLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ).copyWith(
                        isDense: true,
                        contentPadding: const EdgeInsetsDirectional.only(
                          start: AppSpacingTokens.md,
                          top: AppSpacingTokens.md,
                          bottom: AppSpacingTokens.md,
                        ),
                      ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(AppSpacingTokens.xs),
                child: widget.busy
                    ? AppIconButton.tonal(
                        icon: Icons.stop,
                        tooltip: widget.stopTooltip,
                        onPressed: widget.onStop,
                      )
                    : ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _controller,
                        builder: (context, value, _) {
                          final canSend =
                              value.text.trim().isNotEmpty &&
                              _excessLength(value.text) == null;
                          return AppIconButton.filled(
                            icon: Icons.arrow_upward,
                            tooltip: widget.sendTooltip,
                            onPressed: canSend ? _send : null,
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        pill,
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _controller,
          builder: (context, value, _) {
            final length = _excessLength(value.text);
            final message = length == null
                ? null
                : widget.tooLongText?.call(length);
            if (message == null) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(
                top: AppSpacingTokens.xs,
                left: AppSpacingTokens.md,
                right: AppSpacingTokens.md,
              ),
              child: Text(
                message,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
