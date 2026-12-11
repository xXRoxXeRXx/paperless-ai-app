import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'app_icon_button.dart';

/// A multi-line message box in a flat pill on the high surface container,
/// shaped like the search bar, with a filled send button inside it that
/// turns into a tonal stop button while [busy]. Grows up to five lines.
/// Feature code uses this wrapper, never a raw [TextField], for writing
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

  @override
  State<AppMessageField> createState() => _AppMessageFieldState();
}

class _AppMessageFieldState extends State<AppMessageField> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _send() {
    final text = _controller.text.trim();
    if (text.isEmpty || widget.busy) return;
    _controller.clear();
    widget.onSend(text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // The app's input theme outlines text fields; inside the pill
    // the field must stay plain, as in the search bar.
    return Theme(
      data: theme.copyWith(
        inputDecorationTheme: const InputDecorationThemeData(),
      ),
      child: Material(
        color: theme.colorScheme.inputPillSurface,
        shape: const StadiumBorder(),
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizeTokens.searchBar),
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
                          final canSend = value.text.trim().isNotEmpty;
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
  }
}
