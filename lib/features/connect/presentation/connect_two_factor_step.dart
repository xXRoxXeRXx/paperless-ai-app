import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_keyboard_aware_form.dart';
import '../../../core/widgets/app_outlined_text_field.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'connect_flow_controller.dart';
import 'connect_step_shared.dart';

/// Step 3 of the connect flow: verify a two-factor authentication code.
class ConnectTwoFactorStep extends StatelessWidget {
  const ConnectTwoFactorStep({
    super.key,
    required this.flow,
    required this.codeController,
    required this.onSubmit,
    required this.onReturnToCredentials,
    required this.onChangeUrl,
  });

  final TwoFactorStep flow;
  final TextEditingController codeController;
  final VoidCallback onSubmit;
  final VoidCallback onReturnToCredentials;
  final VoidCallback onChangeUrl;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return AppKeyboardAwareForm(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l10n.connectTwoFactorTitle,
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: AppSpacingTokens.md),
          ConnectUrlSummary(url: flow.url, instanceType: flow.instanceType),
          const SizedBox(height: AppSpacingTokens.lg),
          AppOutlinedTextField(
            controller: codeController,
            label: l10n.connectTwoFactorCodeLabel,
            helper: l10n.connectTwoFactorHelp,
            error: flow.codeMissing ? l10n.connectTwoFactorCodeEmpty : null,
            autofocus: true,
            autocorrect: false,
            enabled: !flow.busy && !flow.needsRestart,
            autofillHints: const [AutofillHints.oneTimeCode],
            keyboardType: TextInputType.text,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => onSubmit(),
          ),
          ConnectStatusSection(
            flow: flow,
            busyTitle: l10n.connectVerifyingTwoFactor,
            errorTitle: l10n.connectTwoFactorFailedTitle,
          ),
          const SizedBox(height: AppSpacingTokens.lg),
          AppKeyboardAwareFormAction(
            child: flow.needsRestart
                ? AppButton(
                    label: l10n.connectReturnToSignIn,
                    onPressed: onReturnToCredentials,
                  )
                : AppButton(
                    label: l10n.connectTwoFactorVerifyButton,
                    onPressed: flow.busy ? null : onSubmit,
                  ),
          ),
          const SizedBox(height: AppSpacingTokens.sm),
          if (!flow.needsRestart)
            AppButton(
              label: l10n.connectBack,
              style: AppButtonStyle.text,
              onPressed: flow.busy ? null : onReturnToCredentials,
            ),
          AppButton(
            label: l10n.connectChangeUrl,
            style: AppButtonStyle.text,
            onPressed: flow.busy ? null : onChangeUrl,
          ),
        ],
      ),
    );
  }
}
