import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/connection_controller.dart';
import '../../../core/credentials/credentials.dart';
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
  InstanceError? _urlCheckError;
  bool _checkingUrl = false;
  String? _keyError;
  InstanceError? _checkError;
  bool _checking = false;

  @override
  void dispose() {
    _urlController.dispose();
    _keyController.dispose();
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
        _step = _Step.apiKey;
      });
    } on InstanceError catch (e) {
      if (!mounted) return;
      setState(() {
        _checkingUrl = false;
        _urlCheckError = e;
      });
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
    _urlCheckError = null;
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
            child: ListView(
              padding: const EdgeInsets.all(AppSpacingTokens.md),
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
                  _Step.apiKey => _keyStep(l10n, theme),
                  _Step.check => _checkStep(l10n),
                },
              ],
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

  List<Widget> _keyStep(AppLocalizations l10n, ThemeData theme) => [
    Text(l10n.connectKeyTitle, style: theme.textTheme.headlineSmall),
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
      fieldKey: const Key('connect.apiKey'),
      controller: _keyController,
      label: l10n.connectKeyLabel,
      helper: l10n.connectKeyHelp,
      error: _keyError,
      monospace: true,
      obscureText: true,
      autofocus: true,
      keyboardType: TextInputType.visiblePassword,
      onSubmitted: (_) => _submitKey(),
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

  /// The check as rows, the way the Instance page shows a capabilities
  /// check: a "checking" row, or the failure followed by rows to try
  /// again or to change the key or the URL.
  List<Widget> _checkStep(AppLocalizations l10n) {
    final error = _checkError;
    if (_checking || error == null) {
      return [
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
      ];
    }
    return [
      AppSegmentedList(
        children: [
          AppListItem(
            leadingIcon: Icons.error_outline,
            leadingIconTone: AppIconTone.error,
            title: l10n.connectFailedTitle,
            subtitle: instanceErrorText(l10n, error),
          ),
          AppListItem(
            leadingIcon: Icons.refresh,
            leadingIconTone: AppIconTone.secondary,
            title: l10n.connectTryAgain,
            onTap: _check,
          ),
          AppListItem(
            leadingIcon: Icons.key_outlined,
            leadingIconTone: AppIconTone.secondary,
            title: l10n.connectEditKey,
            onTap: () => _goTo(_Step.apiKey),
          ),
          AppListItem(
            leadingIcon: Icons.dns_outlined,
            leadingIconTone: AppIconTone.secondary,
            title: l10n.connectEditUrl,
            onTap: () => _goTo(_Step.url),
          ),
        ],
      ),
    ];
  }
}

/// Three numbered dots joined by bars, with the step names below:
/// finished steps carry a check, the current one is filled in `primary`.
/// A finished step is announced as done.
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
                      _Step.apiKey => TextAlign.center,
                      _Step.check => TextAlign.end,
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
