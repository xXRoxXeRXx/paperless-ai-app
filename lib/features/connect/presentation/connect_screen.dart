import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/connection_controller.dart';
import '../../../core/credentials/credentials.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/instance/instance_url.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_brand.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_pill.dart';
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
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppBrandMark(size: 24),
            const SizedBox(width: AppSpacingTokens.sm),
            Text(l10n.connectTitle),
          ],
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppBreakpoints.readingWidth,
            ),
            child: ListView(
              padding: const EdgeInsets.all(AppSpacingTokens.lg),
              children: [
                Text(
                  l10n.connectStep(_step.index + 1, _Step.values.length),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: context.ink.accentText,
                  ),
                ),
                const SizedBox(height: AppSpacingTokens.sm),
                _StepIndicator(current: _step),
                const SizedBox(height: AppSpacingTokens.lg),
                ...switch (_step) {
                  _Step.url => _urlStep(l10n, theme),
                  _Step.apiKey => _keyStep(l10n, theme),
                  _Step.check => _checkStep(l10n, theme),
                },
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Technical values (URL, key) are typed in Geist Mono.
  TextStyle? _mono(ThemeData theme) => theme.textTheme.bodyLarge?.copyWith(
    fontFamily: AppTypeTokens.monospaceFamily,
  );

  List<Widget> _urlStep(AppLocalizations l10n, ThemeData theme) => [
    _StepCard(
      children: [
        Text(l10n.connectUrlTitle, style: theme.textTheme.headlineSmall),
        const SizedBox(height: AppSpacingTokens.md),
        TextField(
          key: const Key('connect.url'),
          controller: _urlController,
          style: _mono(theme),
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
      ],
    ),
    const SizedBox(height: AppSpacingTokens.lg),
    AppButton(label: l10n.connectNext, onPressed: _submitUrl),
  ];

  List<Widget> _keyStep(AppLocalizations l10n, ThemeData theme) => [
    _StepCard(
      children: [
        Text(l10n.connectKeyTitle, style: theme.textTheme.headlineSmall),
        const SizedBox(height: AppSpacingTokens.sm),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppPill(
            label: _url.toString(),
            icon: Icons.dns_outlined,
            monospace: true,
          ),
        ),
        const SizedBox(height: AppSpacingTokens.md),
        TextField(
          key: const Key('connect.apiKey'),
          controller: _keyController,
          style: _mono(theme),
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
      ],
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
        _StepCard(
          children: [
            const SizedBox(height: AppSpacingTokens.md),
            const Center(child: CircularProgressIndicator()),
            const SizedBox(height: AppSpacingTokens.md),
            Center(child: Text(l10n.connectChecking)),
            const SizedBox(height: AppSpacingTokens.md),
          ],
        ),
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

/// A connect step's content, framed as an Ink card.
class _StepCard extends StatelessWidget {
  const _StepCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

/// Three numbered dots joined by bars, with the step names below:
/// finished steps carry a check, the current one is filled with the
/// accent. A finished step is announced as done.
class _StepIndicator extends StatelessWidget {
  const _StepIndicator({required this.current});

  final _Step current;

  static String _name(AppLocalizations l10n, _Step step) => switch (step) {
    _Step.url => l10n.connectUrlLabel,
    _Step.apiKey => l10n.connectKeyLabel,
    _Step.check => l10n.connectStepCheck,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ink = context.ink;
    final duration = context.tokens.motionMedium;
    final labelStyle = Theme.of(context).textTheme.labelMedium;

    bool done(_Step step) => step.index < current.index;

    Widget dot(_Step step) {
      final filled = done(step) || step == current;
      return AnimatedContainer(
        duration: duration,
        curve: AppMotionTokens.standard,
        width: AppSizeTokens.stepDot,
        height: AppSizeTokens.stepDot,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: filled ? ink.accent : ink.surface,
          border: Border.all(
            color: filled ? ink.accent : ink.borderStrong,
            width: AppSizeTokens.hairline,
          ),
        ),
        child: done(step)
            ? Icon(
                Icons.check,
                size: AppSizeTokens.iconSmall,
                color: ink.onAccent,
              )
            : Text(
                '${step.index + 1}',
                style: labelStyle?.copyWith(
                  color: filled ? ink.onAccent : ink.muted,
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
          color: reached ? ink.accent : ink.border,
          borderRadius: AppRadii.full,
        ),
      ),
    );

    return AppCard(
      child: Column(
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
                        _Step.apiKey => TextAlign.center,
                        _Step.check => TextAlign.end,
                      },
                      style: labelStyle?.copyWith(
                        color: step == current ? ink.text : ink.muted,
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
      ),
    );
  }
}
