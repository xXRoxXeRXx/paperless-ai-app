import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/connection_controller.dart';
import '../../../core/credentials/credentials.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/instance/instance_url.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../l10n/generated/app_localizations.dart';

enum _Step { url, apiKey, check }

/// The three-step connect flow: Instance URL, API Key, connection check.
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
  final _keyController = TextEditingController();

  _Step _step = _Step.url;
  InstanceUrl? _url;
  String? _urlError;
  String? _keyError;
  InstanceError? _checkError;
  bool _checking = false;

  @override
  void dispose() {
    _urlController.dispose();
    _keyController.dispose();
    super.dispose();
  }

  void _submitUrl() {
    final l10n = AppLocalizations.of(context);
    try {
      final url = InstanceUrl.parse(_urlController.text);
      setState(() {
        _url = url;
        _urlError = null;
        _step = _Step.apiKey;
      });
    } on InstanceError catch (e) {
      setState(() => _urlError = instanceErrorText(l10n, e));
    }
  }

  void _submitKey() {
    if (_keyController.text.trim().isEmpty) {
      setState(() => _keyError = AppLocalizations.of(context).connectKeyEmpty);
      return;
    }
    setState(() {
      _keyError = null;
      _step = _Step.check;
    });
    _check();
  }

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _checkError = null;
    });
    try {
      await ref
          .read(connectionControllerProvider.notifier)
          .connect(Credentials(url: _url!, apiKey: _keyController.text.trim()));
    } on InstanceError catch (e) {
      if (mounted) setState(() => _checkError = e);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  void _goTo(_Step step) => setState(() {
    _step = step;
    _checkError = null;
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.connectTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacingTokens.lg),
          children: [
            Text(
              l10n.connectStep(_step.index + 1, _Step.values.length),
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: AppSpacingTokens.sm),
            LinearProgressIndicator(
              value: (_step.index + 1) / _Step.values.length,
              borderRadius: AppRadii.full,
            ),
            const SizedBox(height: AppSpacingTokens.lg),
            ...switch (_step) {
              _Step.url => _urlStep(l10n, theme),
              _Step.apiKey => _keyStep(l10n, theme),
              _Step.check => _checkStep(l10n, theme),
            },
          ],
        ),
      ),
    );
  }

  List<Widget> _urlStep(AppLocalizations l10n, ThemeData theme) => [
    Text(l10n.connectUrlTitle, style: theme.textTheme.headlineMedium),
    const SizedBox(height: AppSpacingTokens.md),
    TextField(
      key: const Key('connect.url'),
      controller: _urlController,
      autofocus: true,
      autocorrect: false,
      enableSuggestions: false,
      keyboardType: TextInputType.url,
      textInputAction: TextInputAction.next,
      onSubmitted: (_) => _submitUrl(),
      decoration: InputDecoration(
        labelText: l10n.connectUrlLabel,
        hintText: 'https://paperless-ai.example.com',
        helperText: l10n.connectUrlHelp,
        helperMaxLines: 3,
        errorText: _urlError,
        errorMaxLines: 4,
        border: const OutlineInputBorder(),
      ),
    ),
    const SizedBox(height: AppSpacingTokens.lg),
    AppButton(label: l10n.connectNext, onPressed: _submitUrl),
  ];

  List<Widget> _keyStep(AppLocalizations l10n, ThemeData theme) => [
    Text(l10n.connectKeyTitle, style: theme.textTheme.headlineMedium),
    const SizedBox(height: AppSpacingTokens.sm),
    Text(_url.toString(), style: theme.textTheme.bodyMedium),
    const SizedBox(height: AppSpacingTokens.md),
    TextField(
      key: const Key('connect.apiKey'),
      controller: _keyController,
      autofocus: true,
      obscureText: true,
      autocorrect: false,
      enableSuggestions: false,
      enableIMEPersonalizedLearning: false,
      keyboardType: TextInputType.visiblePassword,
      onSubmitted: (_) => _submitKey(),
      decoration: InputDecoration(
        labelText: l10n.connectKeyLabel,
        helperText: l10n.connectKeyHelp,
        helperMaxLines: 4,
        errorText: _keyError,
        border: const OutlineInputBorder(),
      ),
    ),
    const SizedBox(height: AppSpacingTokens.lg),
    AppButton(label: l10n.connectCheckButton, onPressed: _submitKey),
    const SizedBox(height: AppSpacingTokens.sm),
    AppButton(
      label: l10n.connectBack,
      style: AppButtonStyle.text,
      onPressed: () => _goTo(_Step.url),
    ),
  ];

  List<Widget> _checkStep(AppLocalizations l10n, ThemeData theme) {
    final error = _checkError;
    if (_checking || error == null) {
      return [
        const SizedBox(height: AppSpacingTokens.xl),
        const Center(child: CircularProgressIndicator()),
        const SizedBox(height: AppSpacingTokens.md),
        Center(child: Text(l10n.connectChecking)),
      ];
    }
    return [
      AppCard(
        tone: AppCardTone.error,
        // Builder: the text styles come from the card's recolored theme.
        child: Builder(
          builder: (context) {
            final textTheme = Theme.of(context).textTheme;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.error_outline),
                const SizedBox(height: AppSpacingTokens.sm),
                Text(l10n.connectFailedTitle, style: textTheme.titleLarge),
                const SizedBox(height: AppSpacingTokens.sm),
                Text(
                  instanceErrorText(l10n, error),
                  style: textTheme.bodyLarge,
                ),
              ],
            );
          },
        ),
      ),
      const SizedBox(height: AppSpacingTokens.lg),
      AppButton(label: l10n.connectTryAgain, onPressed: _check),
      const SizedBox(height: AppSpacingTokens.sm),
      AppButton(
        label: l10n.connectEditKey,
        style: AppButtonStyle.outlined,
        onPressed: () => _goTo(_Step.apiKey),
      ),
      const SizedBox(height: AppSpacingTokens.sm),
      AppButton(
        label: l10n.connectEditUrl,
        style: AppButtonStyle.text,
        onPressed: () => _goTo(_Step.url),
      ),
    ];
  }
}
