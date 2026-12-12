import 'package:material_ui/material_ui.dart';

import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_keyboard_aware_form.dart';
import '../../../core/widgets/app_outlined_text_field.dart';
import '../../../core/widgets/app_switch_list_item.dart';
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
    this.allowLocalHttp = false,
    this.onAllowLocalHttpChanged,
  });

  final UrlStep flow;
  final TextEditingController urlController;
  final VoidCallback onSubmit;

  /// Called when the user changes the URL, so an error about the URL
  /// checked before can go.
  final VoidCallback? onEdited;

  /// The Allow local HTTP switch under Advanced sign-in options.
  final bool allowLocalHttp;

  /// Called when the user flips [allowLocalHttp]. Null hides the section.
  final ValueChanged<bool>? onAllowLocalHttpChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return AppKeyboardAwareForm(
      child: Column(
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
          if (onAllowLocalHttpChanged case final onChanged?) ...[
            const SizedBox(height: AppSpacingTokens.sm),
            _AdvancedSignInOptions(
              allowLocalHttp: allowLocalHttp,
              enabled: !flow.busy,
              pointedTo: flow.urlError is LocalHttpNotAllowedError,
              onAllowLocalHttpChanged: onChanged,
            ),
          ],
          const SizedBox(height: AppSpacingTokens.lg),
          AppKeyboardAwareFormAction(
            child: AppButton(
              label: l10n.connectNext,
              onPressed: flow.busy ? null : onSubmit,
            ),
          ),
          ConnectStatusSection(
            flow: flow,
            busyTitle: l10n.connectChecking,
            errorTitle: l10n.connectFailedTitle,
          ),
        ],
      ),
    );
  }
}

/// The collapsed Advanced sign-in options with the Allow local HTTP
/// switch and what it means. Opens by itself when [pointedTo] turns true
/// (an error names the switch).
class _AdvancedSignInOptions extends StatefulWidget {
  const _AdvancedSignInOptions({
    required this.allowLocalHttp,
    required this.enabled,
    required this.pointedTo,
    required this.onAllowLocalHttpChanged,
  });

  final bool allowLocalHttp;
  final bool enabled;
  final bool pointedTo;
  final ValueChanged<bool> onAllowLocalHttpChanged;

  @override
  State<_AdvancedSignInOptions> createState() => _AdvancedSignInOptionsState();
}

class _AdvancedSignInOptionsState extends State<_AdvancedSignInOptions> {
  final _controller = ExpansibleController();

  @override
  void didUpdateWidget(_AdvancedSignInOptions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pointedTo && !oldWidget.pointedTo) _controller.expand();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ExpansionTile(
      controller: _controller,
      title: Text(l10n.connectAdvancedOptions),
      initiallyExpanded: widget.allowLocalHttp || widget.pointedTo,
      tilePadding: EdgeInsets.zero,
      childrenPadding: EdgeInsets.zero,
      shape: const Border(),
      collapsedShape: const Border(),
      children: [
        AppSwitchListItem(
          title: l10n.connectAllowLocalHttp,
          subtitle: l10n.connectAllowLocalHttpHelp,
          value: widget.allowLocalHttp,
          onChanged: widget.enabled ? widget.onAllowLocalHttpChanged : null,
        ),
      ],
    );
  }
}
