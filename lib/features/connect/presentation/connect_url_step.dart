import 'package:material_ui/material_ui.dart';

import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_outlined_text_field.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'connect_flow_controller.dart';
import 'connect_step_shared.dart';

/// Step 1 of the connect flow: enter and verify the Instance URL.
class ConnectUrlStep extends StatelessWidget {
  const ConnectUrlStep({
    super.key,
    required this.flow,
    required this.urlController,
    required this.onSubmit,
    this.onEdited,
  });

  final UrlStep flow;
  final TextEditingController urlController;
  final VoidCallback onSubmit;

  /// Called when the user changes the URL, so an error about the URL
  /// checked before can go.
  final VoidCallback? onEdited;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(l10n.connectUrlTitle, style: theme.textTheme.headlineSmall),
        const SizedBox(height: AppSpacingTokens.lg),
        AppOutlinedTextField(
          controller: urlController,
          label: l10n.connectUrlLabel,
          hint: 'https://paperless-ai.example.com',
          helper: l10n.connectUrlHelp,
          error: switch (flow.urlError) {
            null => null,
            final e => instanceErrorText(l10n, e),
          },
          autocorrect: false,
          autofocus: true,
          enabled: !flow.busy,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.next,
          onChanged: onEdited == null ? null : (_) => onEdited!(),
          onSubmitted: (_) => onSubmit(),
        ),
        const SizedBox(height: AppSpacingTokens.lg),
        AppButton(
          label: l10n.connectNext,
          onPressed: flow.busy ? null : onSubmit,
        ),
        ConnectStatusSection(
          flow: flow,
          busyTitle: l10n.connectChecking,
          errorTitle: l10n.connectFailedTitle,
        ),
      ],
    );
  }
}
