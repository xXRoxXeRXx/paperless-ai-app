import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/instance/instance_url.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_outlined_text_field.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_tonal_icon.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'connect_flow_controller.dart';

/// The two-step connect flow: Instance URL, then username/password sign-in.
///
/// On success the connection controller switches to connected and the
/// router moves on to the home screen.
///
/// With [addingAccount] it adds another Account while one is active, under
/// the title "Add account": the active one stays until the sign-in
/// succeeds, and then the new Account's Overview opens.
class ConnectScreen extends ConsumerStatefulWidget {
  const ConnectScreen({super.key, this.addingAccount = false});

  final bool addingAccount;

  @override
  ConsumerState<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends ConsumerState<ConnectScreen> {
  final _urlController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _twoFactorController = TextEditingController();

  ConnectFlowController get _flow =>
      ref.read(connectFlowControllerProvider.notifier);

  @override
  void dispose() {
    _urlController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _twoFactorController.dispose();
    super.dispose();
  }

  /// Keeps secrets in the text fields only while their step is open: the
  /// password while signing in, the code while the 2FA prompt is open.
  void _syncSecretFields(ConnectFlowState? previous, ConnectFlowState next) {
    if (next is! SignInStep) _passwordController.clear();
    if (next is! TwoFactorStep) _twoFactorController.clear();
  }

  void _submitUrl() => _flow.submitUrl(_urlController.text);

  /// Once connected, offers the password manager to save the sign-in (even
  /// when the router already left this screen) and drops the password.
  void _finishSignIn(bool connected) {
    if (!connected) return;
    TextInput.finishAutofillContext();
    if (!mounted) return;
    _passwordController.clear();
    // Already connected before, so the router does not move on by itself.
    if (widget.addingAccount) context.go(AppRoutes.home);
  }

  Future<void> _submitSignIn() async => _finishSignIn(
    await _flow.submitSignIn(
      username: _usernameController.text,
      password: _passwordController.text,
    ),
  );

  Future<void> _submitTwoFactor() async =>
      _finishSignIn(await _flow.submitTwoFactor(_twoFactorController.text));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final flow = ref.watch(connectFlowControllerProvider);
    ref.listen(connectFlowControllerProvider, _syncSecretFields);
    final step = flow.stage;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.addingAccount ? l10n.accountsAdd : l10n.connectTitle,
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppBreakpoints.readingWidth,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacingTokens.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.connectStep(
                      step.index + 1,
                      ConnectStage.values.length,
                    ),
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: AppSpacingTokens.md),
                  _StepIndicator(current: step),
                  const SizedBox(height: AppSpacingTokens.xl),
                  ...switch (flow) {
                    UrlStep() => _urlStep(l10n, theme, flow),
                    SignInStep() => _signInStep(l10n, theme, flow),
                    TwoFactorStep() => _twoFactorStep(l10n, theme, flow),
                  },
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _urlSummary(AppLocalizations l10n, InstanceUrl url) =>
      AppSegmentedList(
        children: [
          AppListItem(
            leading: const AppListLeading.tonalIcon(
              Icons.dns_outlined,
              tone: AppIconTone.secondary,
            ),
            title: l10n.connectUrlLabel,
            subtitle: url.toString(),
          ),
        ],
      );

  List<Widget> _statusSection(
    AppLocalizations l10n,
    ConnectFlowState flow, {
    required String busyTitle,
    required String errorTitle,
  }) {
    if (flow.busy) {
      return [
        const SizedBox(height: AppSpacingTokens.md),
        AppSegmentedList(
          children: [
            AppListItem(
              leading: const AppListLeading.widget(
                SizedBox.square(
                  dimension: AppSizeTokens.tonalIcon,
                  child: Padding(
                    padding: EdgeInsets.all(AppSpacingTokens.sm),
                    child: CircularProgressIndicator(),
                  ),
                ),
              ),
              title: busyTitle,
            ),
          ],
        ),
      ];
    }
    final error = flow.requestError;
    if (error != null) {
      return [
        const SizedBox(height: AppSpacingTokens.md),
        AppSegmentedList(
          children: [
            AppListItem(
              leading: const AppListLeading.tonalIcon(
                Icons.error_outline,
                tone: AppIconTone.error,
              ),
              title: errorTitle,
              subtitle: error is InstanceError
                  ? instanceErrorText(l10n, error)
                  : l10n.connectErrorUnexpected,
            ),
          ],
        ),
      ];
    }
    return const [];
  }

  List<Widget> _urlStep(AppLocalizations l10n, ThemeData theme, UrlStep flow) =>
      [
        Text(l10n.connectUrlTitle, style: theme.textTheme.headlineSmall),
        const SizedBox(height: AppSpacingTokens.lg),
        AppOutlinedTextField(
          controller: _urlController,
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
          onSubmitted: (_) => _submitUrl(),
        ),
        const SizedBox(height: AppSpacingTokens.lg),
        AppButton(
          label: l10n.connectNext,
          onPressed: flow.busy ? null : _submitUrl,
        ),
        ..._statusSection(
          l10n,
          flow,
          busyTitle: l10n.connectChecking,
          errorTitle: l10n.connectFailedTitle,
        ),
      ];

  List<Widget> _signInStep(
    AppLocalizations l10n,
    ThemeData theme,
    SignInStep flow,
  ) => [
    Text(l10n.connectSignInTitle, style: theme.textTheme.headlineSmall),
    const SizedBox(height: AppSpacingTokens.md),
    _urlSummary(l10n, flow.url),
    const SizedBox(height: AppSpacingTokens.lg),
    AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppOutlinedTextField(
            controller: _usernameController,
            label: l10n.connectUsernameLabel,
            error: flow.usernameMissing ? l10n.connectUsernameEmpty : null,
            autofocus: true,
            autocorrect: false,
            enabled: !flow.busy,
            autofillHints: const [AutofillHints.username],
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: AppSpacingTokens.md),
          AppOutlinedTextField(
            controller: _passwordController,
            label: l10n.connectPasswordLabel,
            helper: l10n.connectSignInHelp,
            error: flow.passwordMissing ? l10n.connectPasswordEmpty : null,
            obscureText: true,
            enabled: !flow.busy,
            autofillHints: const [AutofillHints.password],
            keyboardType: TextInputType.visiblePassword,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submitSignIn(),
          ),
        ],
      ),
    ),
    ..._statusSection(
      l10n,
      flow,
      busyTitle: l10n.connectSigningIn,
      errorTitle: l10n.connectSignInFailedTitle,
    ),
    const SizedBox(height: AppSpacingTokens.lg),
    AppButton(
      label: l10n.connectSignInButton,
      onPressed: flow.busy ? null : _submitSignIn,
    ),
    const SizedBox(height: AppSpacingTokens.sm),
    AppButton(
      label: l10n.connectBack,
      style: AppButtonStyle.text,
      onPressed: flow.busy ? null : _flow.changeUrl,
    ),
  ];

  List<Widget> _twoFactorStep(
    AppLocalizations l10n,
    ThemeData theme,
    TwoFactorStep flow,
  ) => [
    Text(l10n.connectTwoFactorTitle, style: theme.textTheme.headlineSmall),
    const SizedBox(height: AppSpacingTokens.md),
    _urlSummary(l10n, flow.url),
    const SizedBox(height: AppSpacingTokens.lg),
    AppOutlinedTextField(
      controller: _twoFactorController,
      label: l10n.connectTwoFactorCodeLabel,
      helper: l10n.connectTwoFactorHelp,
      error: flow.codeMissing ? l10n.connectTwoFactorCodeEmpty : null,
      autofocus: true,
      autocorrect: false,
      enabled: !flow.busy && !flow.needsRestart,
      autofillHints: const [AutofillHints.oneTimeCode],
      keyboardType: TextInputType.text,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _submitTwoFactor(),
    ),
    ..._statusSection(
      l10n,
      flow,
      busyTitle: l10n.connectVerifyingTwoFactor,
      errorTitle: l10n.connectTwoFactorFailedTitle,
    ),
    const SizedBox(height: AppSpacingTokens.lg),
    if (flow.needsRestart)
      AppButton(
        label: l10n.connectReturnToSignIn,
        onPressed: _flow.returnToCredentials,
      )
    else
      AppButton(
        label: l10n.connectTwoFactorVerifyButton,
        onPressed: flow.busy ? null : _submitTwoFactor,
      ),
    const SizedBox(height: AppSpacingTokens.sm),
    if (!flow.needsRestart)
      AppButton(
        label: l10n.connectBack,
        style: AppButtonStyle.text,
        onPressed: flow.busy ? null : _flow.returnToCredentials,
      ),
    AppButton(
      label: l10n.connectChangeUrl,
      style: AppButtonStyle.text,
      onPressed: flow.busy ? null : _flow.changeUrl,
    ),
  ];
}

/// Two numbered dots joined by a bar, with the step names below:
/// finished steps carry a check, the current one is filled in `primary`.
/// A finished step is announced as done.
class _StepIndicator extends StatelessWidget {
  const _StepIndicator({required this.current});

  final ConnectStage current;

  static String _name(AppLocalizations l10n, ConnectStage step) =>
      switch (step) {
        ConnectStage.instanceUrl => l10n.connectUrlLabel,
        ConnectStage.signIn => l10n.connectStepSignIn,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final labelStyle = Theme.of(context).textTheme.labelMedium;

    bool done(ConnectStage step) => step.index < current.index;

    Widget dot(ConnectStage step) {
      final filled = done(step) || step == current;
      return AnimatedContainer(
        duration: AppMotionTokens.medium,
        width: AppSizeTokens.stepDot,
        height: AppSizeTokens.stepDot,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: filled ? colors.primary : colors.surfaceContainerHighest,
          shape: BoxShape.circle,
        ),
        child: done(step)
            ? Icon(
                Icons.check,
                size: AppSizeTokens.iconSmall,
                color: colors.onPrimary,
              )
            : Text(
                '${step.index + 1}',
                style: labelStyle?.copyWith(
                  color: filled ? colors.onPrimary : colors.onSurfaceVariant,
                  fontWeight: AppTypeTokens.emphasis,
                ),
              ),
      );
    }

    Widget bar({required bool reached}) => Expanded(
      child: AnimatedContainer(
        duration: AppMotionTokens.medium,
        height: AppSizeTokens.stepBar,
        margin: const EdgeInsets.symmetric(horizontal: AppSpacingTokens.xs),
        decoration: BoxDecoration(
          color: reached ? colors.primary : colors.surfaceContainerHighest,
          borderRadius: AppRadii.full,
        ),
      ),
    );

    return Column(
      children: [
        Row(
          children: [
            for (final step in ConnectStage.values) ...[
              if (step.index > 0) bar(reached: step.index <= current.index),
              dot(step),
            ],
          ],
        ),
        const SizedBox(height: AppSpacingTokens.sm),
        Row(
          children: [
            for (final step in ConnectStage.values)
              Expanded(
                child: Semantics(
                  label: done(step)
                      ? l10n.connectStepDone(_name(l10n, step))
                      : _name(l10n, step),
                  selected: step == current,
                  excludeSemantics: true,
                  child: Text(
                    _name(l10n, step),
                    textAlign: switch (step) {
                      ConnectStage.instanceUrl => TextAlign.start,
                      ConnectStage.signIn => TextAlign.end,
                    },
                    style: labelStyle?.copyWith(
                      color: step == current
                          ? colors.onSurface
                          : colors.onSurfaceVariant,
                      fontWeight: step == current
                          ? AppTypeTokens.emphasis
                          : null,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
