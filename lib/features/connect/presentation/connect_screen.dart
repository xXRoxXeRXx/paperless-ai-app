import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/instance_client.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/instance/instance_url.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_outlined_text_field.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_tonal_icon.dart';
import '../../../l10n/generated/app_localizations.dart';

enum _Step { url, signIn }

/// The two-step connect flow: Instance URL, then username/password sign-in.
///
/// On success the connection controller switches to connected and the
/// router moves on to the home screen.
class ConnectScreen extends ConsumerStatefulWidget {
  const ConnectScreen({super.key});

  @override
  ConsumerState<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends ConsumerState<ConnectScreen> {
  final _urlController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _twoFactorController = TextEditingController();

  _Step _step = _Step.url;
  InstanceUrl? _url;
  String? _urlError;
  InstanceError? _urlCheckError;
  bool _checkingUrl = false;

  String? _usernameError;
  String? _passwordError;
  InstanceError? _signInError;
  bool _signingIn = false;

  /// Transient 2FA ticket returned by `POST /api/auth/token`. Kept only in
  /// memory while the inline 2FA prompt is open and never persisted.
  String? _twoFactorTicket;
  String? _twoFactorCodeError;
  InstanceError? _twoFactorError;
  bool _verifyingTwoFactor = false;

  bool get _twoFactorNeedsRestart =>
      _twoFactorError is TwoFactorTicketExpiredError ||
      _twoFactorError is TwoFactorLockedError;

  @override
  void dispose() {
    _urlController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _twoFactorController.dispose();
    super.dispose();
  }

  Future<void> _submitUrl() async {
    if (_checkingUrl) return;
    final l10n = AppLocalizations.of(context);
    final InstanceUrl url;
    try {
      url = InstanceUrl.parse(_urlController.text);
    } on InstanceError catch (e) {
      setState(() {
        _urlError = instanceErrorText(l10n, e);
        _urlCheckError = null;
      });
      return;
    }

    setState(() {
      _url = url;
      _urlError = null;
      _urlCheckError = null;
      _checkingUrl = true;
    });
    try {
      await ref.read(connectionControllerProvider.notifier).checkInstance(url);
      if (!mounted) return;
      setState(() {
        _checkingUrl = false;
        _step = _Step.signIn;
      });
    } on InstanceError catch (e) {
      if (!mounted) return;
      setState(() {
        _checkingUrl = false;
        _urlCheckError = e;
      });
    }
  }

  Future<void> _submitSignIn() async {
    if (_signingIn) return;
    final l10n = AppLocalizations.of(context);
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    final usernameError = username.isEmpty ? l10n.connectUsernameEmpty : null;
    final passwordError = password.isEmpty ? l10n.connectPasswordEmpty : null;
    if (usernameError != null || passwordError != null) {
      setState(() {
        _usernameError = usernameError;
        _passwordError = passwordError;
      });
      return;
    }

    setState(() {
      _usernameError = null;
      _passwordError = null;
      _signInError = null;
      _signingIn = true;
    });
    try {
      final result = await ref
          .read(connectionControllerProvider.notifier)
          .signIn(url: _url!, username: username, password: password);
      switch (result) {
        case SignInSuccess():
          TextInput.finishAutofillContext();
          _passwordController.clear();
        case SignInTwoFactorRequired(:final ticket):
          if (mounted) {
            setState(() {
              _twoFactorTicket = ticket;
              _twoFactorController.clear();
              _twoFactorCodeError = null;
              _twoFactorError = null;
            });
          }
      }
    } on InstanceError catch (e) {
      if (mounted) setState(() => _signInError = e);
    } finally {
      if (mounted) setState(() => _signingIn = false);
    }
  }

  Future<void> _submitTwoFactor() async {
    if (_verifyingTwoFactor || _twoFactorNeedsRestart) return;
    final ticket = _twoFactorTicket;
    if (ticket == null) return;
    final l10n = AppLocalizations.of(context);
    final code = _twoFactorController.text.trim();
    if (code.isEmpty) {
      setState(() => _twoFactorCodeError = l10n.connectTwoFactorCodeEmpty);
      return;
    }

    setState(() {
      _twoFactorCodeError = null;
      _twoFactorError = null;
      _verifyingTwoFactor = true;
    });
    try {
      await ref
          .read(connectionControllerProvider.notifier)
          .verifyTwoFactor(url: _url!, ticket: ticket, code: code);
      TextInput.finishAutofillContext();
      _passwordController.clear();
      _twoFactorController.clear();
      if (mounted) setState(() => _twoFactorTicket = null);
    } on InstanceError catch (e) {
      if (mounted) setState(() => _twoFactorError = e);
    } finally {
      if (mounted) setState(() => _verifyingTwoFactor = false);
    }
  }

  void _returnToCredentials() => setState(() {
    _twoFactorTicket = null;
    _twoFactorController.clear();
    _twoFactorCodeError = null;
    _twoFactorError = null;
    _signInError = null;
  });

  void _goTo(_Step step) => setState(() {
    _step = step;
    _urlCheckError = null;
    _signInError = null;
    _usernameError = null;
    _passwordError = null;
    _twoFactorTicket = null;
    _twoFactorController.clear();
    _twoFactorCodeError = null;
    _twoFactorError = null;
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.connectTitle)),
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
                    l10n.connectStep(_step.index + 1, _Step.values.length),
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: AppSpacingTokens.md),
                  _StepIndicator(current: _step),
                  const SizedBox(height: AppSpacingTokens.xl),
                  ...switch (_step) {
                    _Step.url => _urlStep(l10n, theme),
                    _Step.signIn =>
                      _twoFactorTicket != null
                          ? _twoFactorStep(l10n, theme)
                          : _signInStep(l10n, theme),
                  },
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _urlStep(AppLocalizations l10n, ThemeData theme) => [
    Text(l10n.connectUrlTitle, style: theme.textTheme.headlineSmall),
    const SizedBox(height: AppSpacingTokens.lg),
    AppOutlinedTextField(
      fieldKey: const Key('connect.url'),
      controller: _urlController,
      label: l10n.connectUrlLabel,
      hint: 'https://paperless-ai.example.com',
      helper: l10n.connectUrlHelp,
      error: _urlError,
      monospace: true,
      autofocus: true,
      enabled: !_checkingUrl,
      keyboardType: TextInputType.url,
      textInputAction: TextInputAction.next,
      onSubmitted: (_) => _submitUrl(),
    ),
    const SizedBox(height: AppSpacingTokens.lg),
    AppButton(
      label: l10n.connectNext,
      onPressed: _checkingUrl ? null : _submitUrl,
    ),
    if (_checkingUrl) ...[
      const SizedBox(height: AppSpacingTokens.md),
      AppSegmentedList(
        children: [
          AppListItem(
            leading: const SizedBox.square(
              dimension: AppSizeTokens.tonalIcon,
              child: Padding(
                padding: EdgeInsets.all(AppSpacingTokens.sm),
                child: CircularProgressIndicator(),
              ),
            ),
            title: l10n.connectChecking,
          ),
        ],
      ),
    ] else if (_urlCheckError != null) ...[
      const SizedBox(height: AppSpacingTokens.md),
      AppSegmentedList(
        children: [
          AppListItem(
            leadingIcon: Icons.error_outline,
            leadingIconTone: AppIconTone.error,
            title: l10n.connectFailedTitle,
            subtitle: instanceErrorText(l10n, _urlCheckError!),
          ),
        ],
      ),
    ],
  ];

  List<Widget> _signInStep(AppLocalizations l10n, ThemeData theme) => [
    Text(l10n.connectSignInTitle, style: theme.textTheme.headlineSmall),
    const SizedBox(height: AppSpacingTokens.md),
    AppSegmentedList(
      children: [
        AppListItem(
          leadingIcon: Icons.dns_outlined,
          leadingIconTone: AppIconTone.secondary,
          title: l10n.connectUrlLabel,
          subtitle: _url.toString(),
          monospaceSubtitle: true,
        ),
      ],
    ),
    const SizedBox(height: AppSpacingTokens.lg),
    AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppOutlinedTextField(
            fieldKey: const Key('connect.username'),
            controller: _usernameController,
            label: l10n.connectUsernameLabel,
            error: _usernameError,
            autofocus: true,
            autocorrect: false,
            enabled: !_signingIn,
            autofillHints: const [AutofillHints.username],
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: AppSpacingTokens.md),
          AppOutlinedTextField(
            fieldKey: const Key('connect.password'),
            controller: _passwordController,
            label: l10n.connectPasswordLabel,
            helper: l10n.connectSignInHelp,
            error: _passwordError,
            obscureText: true,
            enabled: !_signingIn,
            autofillHints: const [AutofillHints.password],
            keyboardType: TextInputType.visiblePassword,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submitSignIn(),
          ),
        ],
      ),
    ),
    if (_signingIn) ...[
      const SizedBox(height: AppSpacingTokens.md),
      AppSegmentedList(
        children: [
          AppListItem(
            leading: const SizedBox.square(
              dimension: AppSizeTokens.tonalIcon,
              child: Padding(
                padding: EdgeInsets.all(AppSpacingTokens.sm),
                child: CircularProgressIndicator(),
              ),
            ),
            title: l10n.connectSigningIn,
          ),
        ],
      ),
    ] else if (_signInError != null) ...[
      const SizedBox(height: AppSpacingTokens.md),
      AppSegmentedList(
        children: [
          AppListItem(
            leadingIcon: Icons.error_outline,
            leadingIconTone: AppIconTone.error,
            title: l10n.connectSignInFailedTitle,
            subtitle: instanceErrorText(l10n, _signInError!),
          ),
        ],
      ),
    ],
    const SizedBox(height: AppSpacingTokens.lg),
    AppButton(
      label: l10n.connectSignInButton,
      onPressed: _signingIn ? null : _submitSignIn,
    ),
    const SizedBox(height: AppSpacingTokens.sm),
    AppButton(
      label: l10n.connectBack,
      style: AppButtonStyle.text,
      onPressed: _signingIn ? null : () => _goTo(_Step.url),
    ),
  ];

  List<Widget> _twoFactorStep(AppLocalizations l10n, ThemeData theme) => [
    Text(l10n.connectTwoFactorTitle, style: theme.textTheme.headlineSmall),
    const SizedBox(height: AppSpacingTokens.md),
    AppSegmentedList(
      children: [
        AppListItem(
          leadingIcon: Icons.dns_outlined,
          leadingIconTone: AppIconTone.secondary,
          title: l10n.connectUrlLabel,
          subtitle: _url.toString(),
          monospaceSubtitle: true,
        ),
      ],
    ),
    const SizedBox(height: AppSpacingTokens.lg),
    AppOutlinedTextField(
      fieldKey: const Key('connect.twoFactorCode'),
      controller: _twoFactorController,
      label: l10n.connectTwoFactorCodeLabel,
      helper: l10n.connectTwoFactorHelp,
      error: _twoFactorCodeError,
      monospace: true,
      autofocus: true,
      autocorrect: false,
      enabled: !_verifyingTwoFactor && !_twoFactorNeedsRestart,
      autofillHints: const [AutofillHints.oneTimeCode],
      keyboardType: TextInputType.text,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _submitTwoFactor(),
    ),
    if (_verifyingTwoFactor) ...[
      const SizedBox(height: AppSpacingTokens.md),
      AppSegmentedList(
        children: [
          AppListItem(
            leading: const SizedBox.square(
              dimension: AppSizeTokens.tonalIcon,
              child: Padding(
                padding: EdgeInsets.all(AppSpacingTokens.sm),
                child: CircularProgressIndicator(),
              ),
            ),
            title: l10n.connectVerifyingTwoFactor,
          ),
        ],
      ),
    ] else if (_twoFactorError != null) ...[
      const SizedBox(height: AppSpacingTokens.md),
      AppSegmentedList(
        children: [
          AppListItem(
            leadingIcon: Icons.error_outline,
            leadingIconTone: AppIconTone.error,
            title: l10n.connectTwoFactorFailedTitle,
            subtitle: instanceErrorText(l10n, _twoFactorError!),
          ),
        ],
      ),
    ],
    const SizedBox(height: AppSpacingTokens.lg),
    if (_twoFactorNeedsRestart)
      AppButton(
        label: l10n.connectReturnToSignIn,
        onPressed: _returnToCredentials,
      )
    else
      AppButton(
        label: l10n.connectTwoFactorVerifyButton,
        onPressed: _verifyingTwoFactor ? null : _submitTwoFactor,
      ),
    const SizedBox(height: AppSpacingTokens.sm),
    if (!_twoFactorNeedsRestart)
      AppButton(
        label: l10n.connectBack,
        style: AppButtonStyle.text,
        onPressed: _verifyingTwoFactor ? null : _returnToCredentials,
      ),
    AppButton(
      label: l10n.connectChangeUrl,
      style: AppButtonStyle.text,
      onPressed: _verifyingTwoFactor ? null : () => _goTo(_Step.url),
    ),
  ];
}

/// Two numbered dots joined by a bar, with the step names below:
/// finished steps carry a check, the current one is filled in `primary`.
/// A finished step is announced as done.
class _StepIndicator extends StatelessWidget {
  const _StepIndicator({required this.current});

  final _Step current;

  static String _name(AppLocalizations l10n, _Step step) => switch (step) {
    _Step.url => l10n.connectUrlLabel,
    _Step.signIn => l10n.connectStepSignIn,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final duration = context.tokens.motionMedium;
    final labelStyle = Theme.of(context).textTheme.labelMedium;

    bool done(_Step step) => step.index < current.index;

    Widget dot(_Step step) {
      final filled = done(step) || step == current;
      return AnimatedContainer(
        duration: duration,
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
        duration: duration,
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
            for (final step in _Step.values) ...[
              if (step.index > 0) bar(reached: step.index <= current.index),
              dot(step),
            ],
          ],
        ),
        const SizedBox(height: AppSpacingTokens.sm),
        Row(
          children: [
            for (final step in _Step.values)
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
                      _Step.url => TextAlign.start,
                      _Step.signIn => TextAlign.end,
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
