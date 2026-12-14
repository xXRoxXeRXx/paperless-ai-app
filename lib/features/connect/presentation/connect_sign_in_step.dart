import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/instance/instance_type.dart';
import '../../../core/instance/paperless_ngx_sso.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_keyboard_aware_form.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_outlined_text_field.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_snack_bar.dart';
import '../../../core/widgets/app_tonal_icon.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'connect_flow_controller.dart';
import 'connect_step_shared.dart';

/// Step 2 of the connect flow: sign in with username and password or with
/// a pasted API Key (Paperless-AI) or API Token (Paperless-ngx).
class ConnectSignInStep extends StatelessWidget {
  const ConnectSignInStep({
    super.key,
    required this.flow,
    required this.usernameController,
    required this.passwordController,
    required this.tokenController,
    required this.onSubmit,
    required this.onUseMethod,
    required this.onSso,
    required this.onAppSso,
    required this.onBack,
  });

  final SignInStep flow;
  final TextEditingController usernameController;
  final TextEditingController passwordController;
  final TextEditingController tokenController;

  /// Signs in with what [flow]'s method asks for.
  final VoidCallback onSubmit;
  final ValueChanged<SignInMethod> onUseMethod;

  /// Signs in with single sign-on at one of [flow]'s providers.
  final ValueChanged<NgxSsoProvider> onSso;

  /// Signs in with the single sign-on of a Paperless-AI Instance.
  final VoidCallback onAppSso;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final byToken = flow.method == SignInMethod.apiToken;
    final ngx = flow.instanceType == InstanceType.paperlessNgx;
    return AppKeyboardAwareForm(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l10n.connectSignInTitle, style: theme.textTheme.headlineSmall),
          const SizedBox(height: AppSpacingTokens.md),
          ConnectUrlSummary(url: flow.url, instanceType: flow.instanceType),
          const SizedBox(height: AppSpacingTokens.lg),
          if (flow.passwordSignInDisabled) ...[
            AppSegmentedList(
              children: [
                AppListItem(
                  leading: const AppListLeading.tonalIcon(
                    Icons.info_outline,
                    tone: AppIconTone.secondary,
                  ),
                  title: l10n.connectPasswordSignInDisabledTitle,
                  subtitle: flow.appSso != null
                      ? l10n.connectPasswordSignInDisabledBodySso
                      : l10n.connectPasswordSignInDisabledBody,
                ),
              ],
            ),
            const SizedBox(height: AppSpacingTokens.lg),
          ],
          if (byToken)
            AppOutlinedTextField(
              controller: tokenController,
              label: ngx ? l10n.connectApiTokenLabel : l10n.connectApiKeyLabel,
              helper: ngx ? l10n.connectApiTokenHelp : l10n.connectApiKeyHelp,
              error: flow.tokenMissing
                  ? (ngx ? l10n.connectApiTokenEmpty : l10n.connectApiKeyEmpty)
                  : null,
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
          if (flow.appSso case final offer?) ...[
            const SizedBox(height: AppSpacingTokens.sm),
            AppButton(
              label: offer.label ?? l10n.connectSignInWithSso,
              style: AppButtonStyle.tonal,
              onPressed: flow.busy ? null : onAppSso,
            ),
          ],
          if (flow.appSsoHint) ...[
            const SizedBox(height: AppSpacingTokens.md),
            AppSegmentedList(
              children: [
                AppListItem(
                  leading: const AppListLeading.tonalIcon(
                    Icons.info_outline,
                    tone: AppIconTone.secondary,
                  ),
                  title: l10n.connectAppSsoHintTitle,
                  subtitle: l10n.connectAppSsoHintBody(ssoRedirectUri),
                  action: AppIconButton.compact(
                    icon: Icons.content_copy_outlined,
                    tooltip: l10n.connectCopyRedirectUri,
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      await Clipboard.setData(
                        const ClipboardData(text: ssoRedirectUri),
                      );
                      showAppSnackBar(messenger, l10n.connectRedirectUriCopied);
                    },
                  ),
                ),
              ],
            ),
          ],
          for (final provider in flow.ssoProviders) ...[
            const SizedBox(height: AppSpacingTokens.sm),
            AppButton(
              label: l10n.connectSignInWithProvider(provider.name),
              style: AppButtonStyle.tonal,
              onPressed: flow.busy ? null : () => onSso(provider),
            ),
          ],
          if (!flow.passwordSignInDisabled) ...[
            const SizedBox(height: AppSpacingTokens.sm),
            AppButton(
              label: byToken
                  ? l10n.connectUsePassword
                  : ngx
                  ? l10n.connectUseApiToken
                  : l10n.connectUseApiKey,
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
