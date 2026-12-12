import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_keyboard_aware_form.dart';
import '../../../core/widgets/app_outlined_text_field.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'connect_flow_controller.dart';
import 'connect_step_shared.dart';

/// Step 2 of the connect flow: sign in with username and password or, on a
/// Paperless-ngx Instance, with a pasted API Token.
class ConnectSignInStep extends StatelessWidget {
  const ConnectSignInStep({
    super.key,
    required this.flow,
    required this.usernameController,
    required this.passwordController,
    required this.tokenController,
    required this.onSubmit,
    required this.onUseMethod,
    required this.onBack,
  });

  final SignInStep flow;
  final TextEditingController usernameController;
  final TextEditingController passwordController;
  final TextEditingController tokenController;

  /// Signs in with what [flow]'s method asks for.
  final VoidCallback onSubmit;
  final ValueChanged<SignInMethod> onUseMethod;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final byToken = flow.method == SignInMethod.apiToken;
    return AppKeyboardAwareForm(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l10n.connectSignInTitle, style: theme.textTheme.headlineSmall),
          const SizedBox(height: AppSpacingTokens.md),
          ConnectUrlSummary(url: flow.url, instanceType: flow.instanceType),
          const SizedBox(height: AppSpacingTokens.lg),
          if (byToken)
            AppOutlinedTextField(
              controller: tokenController,
              label: l10n.connectApiTokenLabel,
              helper: l10n.connectApiTokenHelp,
              error: flow.tokenMissing ? l10n.connectApiTokenEmpty : null,
              obscureText: true,
              autofocus: true,
              autocorrect: false,
              enabled: !flow.busy,
              keyboardType: TextInputType.visiblePassword,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => onSubmit(),
            )
          else
            AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppOutlinedTextField(
                    controller: usernameController,
                    label: l10n.connectUsernameLabel,
                    error: flow.usernameMissing
                        ? l10n.connectUsernameEmpty
                        : null,
                    autofocus: true,
                    autocorrect: false,
                    enabled: !flow.busy,
                    autofillHints: const [AutofillHints.username],
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: AppSpacingTokens.md),
                  AppOutlinedTextField(
                    controller: passwordController,
                    label: l10n.connectPasswordLabel,
                    helper: l10n.connectSignInHelp,
                    error: flow.passwordMissing
                        ? l10n.connectPasswordEmpty
                        : null,
                    obscureText: true,
                    enabled: !flow.busy,
                    autofillHints: const [AutofillHints.password],
                    keyboardType: TextInputType.visiblePassword,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => onSubmit(),
                  ),
                ],
              ),
            ),
          ConnectStatusSection(
            flow: flow,
            busyTitle: l10n.connectSigningIn,
            errorTitle: l10n.connectSignInFailedTitle,
          ),
          const SizedBox(height: AppSpacingTokens.lg),
          AppKeyboardAwareFormAction(
            child: AppButton(
              label: l10n.connectSignInButton,
              onPressed: flow.busy ? null : onSubmit,
            ),
          ),
          if (flow.offersApiToken) ...[
            const SizedBox(height: AppSpacingTokens.sm),
            AppButton(
              label: byToken
                  ? l10n.connectUsePassword
                  : l10n.connectUseApiToken,
              style: AppButtonStyle.text,
              onPressed: flow.busy
                  ? null
                  : () => onUseMethod(
                      byToken ? SignInMethod.password : SignInMethod.apiToken,
                    ),
            ),
          ],
          const SizedBox(height: AppSpacingTokens.sm),
          AppButton(
            label: l10n.connectBack,
            style: AppButtonStyle.text,
            onPressed: flow.busy ? null : onBack,
          ),
        ],
      ),
    );
  }
}
