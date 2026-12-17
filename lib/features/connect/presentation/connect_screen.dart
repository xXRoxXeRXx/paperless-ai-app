import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/clock/now.dart';
import '../../../core/credentials/credentials.dart';
import '../../../core/instance/paperless_ngx_sso.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/client_certificate_picker.dart';
import 'connect_flow_controller.dart';
import 'connect_sign_in_step.dart';
import 'connect_two_factor_step.dart';
import 'connect_url_step.dart';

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
  final _tokenController = TextEditingController();

  /// The Allow local HTTP switch of the advanced sign-in options. Kept for
  /// this flow only: a stored `http://` Account needs no switch.
  bool _allowLocalHttp = false;

  /// The Proxy Header rows of the advanced sign-in options, kept while
  /// this screen is open so Change URL offers them again.
  final _proxyHeaders = <ProxyHeaderFields>[];

  /// The Client Certificate file the user picked and has not had checked
  /// yet; its password goes into [_certificatePasswordController].
  PickedCertificateFile? _pickedCertificate;
  final _certificatePasswordController = TextEditingController();

  /// The checked Client Certificate, kept while this screen is open so
  /// Change URL offers it again.
  ClientCertificate? _clientCertificate;

  ConnectFlowController get _flow =>
      ref.read(connectFlowControllerProvider.notifier);

  @override
  void dispose() {
    _urlController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _twoFactorController.dispose();
    _tokenController.dispose();
    _certificatePasswordController.dispose();
    for (final fields in _proxyHeaders) {
      fields.dispose();
    }
    super.dispose();
  }

  /// Keeps secrets in the text fields only while their step is open: the
  /// password and the API Token while signing in, the code while the 2FA
  /// prompt is open.
  void _syncSecretFields(ConnectFlowState? previous, ConnectFlowState next) {
    if (next is! SignInStep) {
      _passwordController.clear();
      _tokenController.clear();
    }
    if (next is! TwoFactorStep) _twoFactorController.clear();
  }

  /// Checks a picked Client Certificate first, if there is one, then the
  /// URL with everything under the advanced sign-in options.
  Future<void> _submitUrl() async {
    if (_pickedCertificate != null && !await _useCertificate()) return;
    await _flow.submitUrl(
      _urlController.text,
      allowLocalHttp: _allowLocalHttp,
      proxyHeaders: [for (final fields in _proxyHeaders) fields.entry],
      clientCertificate: _clientCertificate,
    );
  }

  Future<void> _chooseCertificate() async {
    final picked = await ref.read(clientCertificatePickerProvider).pick();
    if (picked == null || !mounted) return;
    setState(() {
      _pickedCertificate = picked;
      _clientCertificate = null;
      _certificatePasswordController.clear();
    });
    _flow.urlEdited();
  }

  /// Checks the picked file with the typed password; returns whether it
  /// can be used. The file and the password go once it is checked.
  Future<bool> _useCertificate() async {
    final picked = _pickedCertificate;
    if (picked == null) return true;
    final certificate = await _flow.checkClientCertificate(
      picked.bytes,
      _certificatePasswordController.text,
    );
    if (certificate == null || !mounted) return false;
    setState(() {
      _clientCertificate = certificate;
      _pickedCertificate = null;
      _certificatePasswordController.clear();
    });
    return true;
  }

  void _removeCertificate() {
    setState(() {
      _clientCertificate = null;
      _pickedCertificate = null;
      _certificatePasswordController.clear();
    });
    _flow.urlEdited();
  }

  void _addProxyHeader() =>
      setState(() => _proxyHeaders.add(ProxyHeaderFields()));

  void _removeProxyHeader(int index) {
    final removed = _proxyHeaders[index];
    setState(() => _proxyHeaders.removeAt(index));
    // Its fields let go of the controllers only once they are rebuilt.
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
    _flow.urlEdited();
  }

  void _setAllowLocalHttp(bool value) {
    setState(() => _allowLocalHttp = value);
    // An error about the URL may not hold under the other choice.
    _flow.urlEdited();
  }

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

  /// Signs in with single sign-on at [provider]: no password, so nothing
  /// to offer the password manager.
  Future<void> _submitSso(NgxSsoProvider provider) async {
    final connected = await _flow.submitSso(provider);
    if (connected && mounted && widget.addingAccount) {
      context.go(AppRoutes.home);
    }
  }

  /// Signs in with the single sign-on of a Paperless-AI Instance.
  Future<void> _submitAppSso() async {
    final connected = await _flow.submitAppSso();
    if (connected && mounted && widget.addingAccount) {
      context.go(AppRoutes.home);
    }
  }

  Future<void> _submitSignIn() async {
    final flow = ref.read(connectFlowControllerProvider);
    if (flow is SignInStep && flow.method == SignInMethod.apiToken) {
      final connected = await _flow.submitApiToken(_tokenController.text);
      if (connected && mounted) _tokenController.clear();
      // A token is no password: nothing to offer the password manager.
      if (connected && mounted && widget.addingAccount) {
        context.go(AppRoutes.home);
      }
      return;
    }
    _finishSignIn(
      await _flow.submitSignIn(
        username: _usernameController.text,
        password: _passwordController.text,
      ),
    );
  }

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
        actions: [
          AppIconButton(
            icon: Icons.bug_report_outlined,
            tooltip: l10n.logsTitle,
            onPressed: () => context.push(AppRoutes.logs),
          ),
        ],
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
                  switch (flow) {
                    UrlStep() => ConnectUrlStep(
                      flow: flow,
                      urlController: _urlController,
                      onSubmit: _submitUrl,
                      onEdited: _flow.urlEdited,
                      allowLocalHttp: _allowLocalHttp,
                      onAllowLocalHttpChanged: _setAllowLocalHttp,
                      proxyHeaders: _proxyHeaders,
                      onAddProxyHeader: _addProxyHeader,
                      onRemoveProxyHeader: _removeProxyHeader,
                      clientCertificate: ClientCertificateFields(
                        certificate: _clientCertificate,
                        pickedName: _pickedCertificate?.name,
                        password: _certificatePasswordController,
                        onChoose: _chooseCertificate,
                        onUse: _useCertificate,
                        onRemove: _removeCertificate,
                      ),
                      now: ref.watch(nowProvider)(),
                    ),
                    SignInStep() => ConnectSignInStep(
                      flow: flow,
                      usernameController: _usernameController,
                      passwordController: _passwordController,
                      tokenController: _tokenController,
                      onSubmit: _submitSignIn,
                      onUseMethod: _flow.useSignInMethod,
                      onSso: _submitSso,
                      onAppSso: _submitAppSso,
                      onBack: _flow.changeUrl,
                    ),
                    TwoFactorStep() => ConnectTwoFactorStep(
                      flow: flow,
                      codeController: _twoFactorController,
                      onSubmit: _submitTwoFactor,
                      onReturnToCredentials: _flow.returnToCredentials,
                      onChangeUrl: _flow.changeUrl,
                    ),
                  },
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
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
