import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'app_icon_button.dart';

/// A multi-line message box in a pill (Material 3 Expressive), with a
/// send button inside it that turns into a stop button while [busy].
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
    final ink = context.ink;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacingTokens.lg,
        AppSpacingTokens.xs,
        AppSpacingTokens.xs,
        AppSpacingTokens.xs,
      ),
      decoration: BoxDecoration(
        color: ink.surface,
        borderRadius: AppRadii.full,
        border: Border.all(
          color: ink.borderStrong,
          width: AppSizeTokens.hairline,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: AppSpacingTokens.sm,
              ),
              child: TextField(
                controller: _controller,
                minLines: 1,
                maxLines: 5,
                textInputAction: TextInputAction.send,
                textCapitalization: TextCapitalization.sentences,
                onSubmitted: (_) => _send(),
                decoration: InputDecoration.collapsed(hintText: widget.hint)
                    .copyWith(isDense: true),
              ),
            ),
          ),
          const SizedBox(width: AppSpacingTokens.sm),
          widget.busy
              ? AppIconButton.tonal(
                  icon: Icons.stop,
                  tooltip: widget.stopTooltip,
                  onPressed: widget.onStop,
                )
              : AppIconButton.filled(
                  icon: Icons.arrow_upward,
                  tooltip: widget.sendTooltip,
                  onPressed: _send,
                ),
        ],
      ),
    );
  }
}
