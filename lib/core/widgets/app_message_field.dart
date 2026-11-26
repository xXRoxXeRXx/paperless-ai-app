import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// A multi-line message box with a send button that turns into a stop
/// button while [busy]. Feature code uses this wrapper, never a raw
/// [TextField], for writing messages.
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
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Expanded(
        child: TextField(
          controller: _controller,
          minLines: 1,
          maxLines: 5,
          textInputAction: TextInputAction.send,
          textCapitalization: TextCapitalization.sentences,
          onSubmitted: (_) => _send(),
          decoration: InputDecoration(hintText: widget.hint),
        ),
      ),
      const SizedBox(width: AppSpacingTokens.sm),
      widget.busy
          ? IconButton.filledTonal(
              icon: const Icon(Icons.stop),
              tooltip: widget.stopTooltip,
              onPressed: widget.onStop,
            )
          : IconButton.filled(
              icon: const Icon(Icons.arrow_upward),
              tooltip: widget.sendTooltip,
              onPressed: _send,
            ),
    ],
  );
}
