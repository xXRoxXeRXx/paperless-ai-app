import 'package:material_ui/material_ui.dart';

import '../../../core/credentials/credentials.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_keyboard_aware_form.dart';
import '../../../core/widgets/app_outlined_text_field.dart';
import '../../../core/widgets/app_switch_list_item.dart';
import '../../../core/widgets/date_format.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'connect_flow_controller.dart';
import 'connect_step_shared.dart';

/// The text fields of one Proxy Header row under the advanced sign-in
/// options. Whoever creates it disposes it.
class ProxyHeaderFields {
  final name = TextEditingController();
  final value = TextEditingController();

  /// The row as typed, for [ConnectFlowController.submitUrl].
  (String, String) get entry => (name.text, value.text);

  void dispose() {
    name.dispose();
    value.dispose();
  }
}

/// The Client Certificate under the advanced sign-in options: what the
/// user picked or had checked, and what the buttons do. Rebuilt by the
/// screen on every change; the screen owns [password].
class ClientCertificateFields {
  const ClientCertificateFields({
    required this.password,
    required this.onChoose,
    required this.onUse,
    required this.onRemove,
    this.certificate,
    this.pickedName,
  });

  /// The checked Client Certificate; null while none is.
  final ClientCertificate? certificate;

  /// The name of a picked file that is not checked yet: its password
  /// field shows.
  final String? pickedName;

  /// The password of the picked file.
  final TextEditingController password;

  /// Opens the file picker.
  final VoidCallback onChoose;

  /// Checks the picked file with the typed password.
  final VoidCallback onUse;

  /// Removes the picked or checked Client Certificate.
  final VoidCallback onRemove;

  /// Whether the user picked or had checked one, so the advanced sign-in
  /// options start open.
  bool get isSet => certificate != null || pickedName != null;
}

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
    this.proxyHeaders = const [],
    this.onAddProxyHeader,
    this.onRemoveProxyHeader,
    this.clientCertificate,
    this.now,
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

  /// The Proxy Header rows under Advanced sign-in options.
  final List<ProxyHeaderFields> proxyHeaders;

  /// Adds a Proxy Header row. Null hides the Proxy Headers.
  final VoidCallback? onAddProxyHeader;

  /// Removes the Proxy Header row at an index.
  final ValueChanged<int>? onRemoveProxyHeader;

  /// The Client Certificate under Advanced sign-in options. Null hides
  /// it.
  final ClientCertificateFields? clientCertificate;

  /// The time a Client Certificate's expiry is shown against.
  final DateTime? now;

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
              pointedTo: flow.pointsToAdvancedOptions,
              onAllowLocalHttpChanged: onChanged,
              proxyHeaders: proxyHeaders,
              proxyHeadersError: switch (flow.proxyHeadersError) {
                null => null,
                final e => instanceErrorText(l10n, e),
              },
              onAddProxyHeader: onAddProxyHeader,
              onRemoveProxyHeader: onRemoveProxyHeader,
              onEdited: onEdited,
              clientCertificate: clientCertificate,
              clientCertificateError: switch (flow.clientCertificateError) {
                null => null,
                final e => instanceErrorText(l10n, e),
              },
              now: now ?? DateTime.now(),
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

/// The collapsed Advanced sign-in options: the Allow local HTTP switch and
/// what it means, then the Proxy Headers, then the Client Certificate.
/// Opens by itself when [pointedTo] turns true (an error names something
/// in it).
class _AdvancedSignInOptions extends StatefulWidget {
  const _AdvancedSignInOptions({
    required this.allowLocalHttp,
    required this.enabled,
    required this.pointedTo,
    required this.onAllowLocalHttpChanged,
    required this.proxyHeaders,
    required this.proxyHeadersError,
    required this.onAddProxyHeader,
    required this.onRemoveProxyHeader,
    required this.onEdited,
    required this.clientCertificate,
    required this.clientCertificateError,
    required this.now,
  });

  final bool allowLocalHttp;
  final bool enabled;
  final bool pointedTo;
  final ValueChanged<bool> onAllowLocalHttpChanged;
  final List<ProxyHeaderFields> proxyHeaders;
  final String? proxyHeadersError;
  final VoidCallback? onAddProxyHeader;
  final ValueChanged<int>? onRemoveProxyHeader;
  final VoidCallback? onEdited;
  final ClientCertificateFields? clientCertificate;
  final String? clientCertificateError;
  final DateTime now;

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
    final theme = Theme.of(context);
    final onEdited = widget.onEdited;
    return ExpansionTile(
      controller: _controller,
      title: Text(l10n.connectAdvancedOptions),
      initiallyExpanded:
          widget.allowLocalHttp ||
          widget.pointedTo ||
          widget.proxyHeaders.isNotEmpty ||
          (widget.clientCertificate?.isSet ?? false),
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
        if (widget.onAddProxyHeader case final onAdd?) ...[
          const SizedBox(height: AppSpacingTokens.md),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              l10n.connectProxyHeaders,
              style: theme.textTheme.titleSmall,
            ),
          ),
          const SizedBox(height: AppSpacingTokens.xs),
          Text(
            l10n.connectProxyHeadersHelp,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          for (final (i, fields) in widget.proxyHeaders.indexed) ...[
            const SizedBox(height: AppSpacingTokens.md),
            Row(
              key: ObjectKey(fields),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppOutlinedTextField(
                        controller: fields.name,
                        label: l10n.connectProxyHeaderName,
                        hint: 'X-Proxy-Auth',
                        monospace: true,
                        enabled: widget.enabled,
                        textInputAction: TextInputAction.next,
                        onChanged: onEdited == null ? null : (_) => onEdited(),
                      ),
                      const SizedBox(height: AppSpacingTokens.sm),
                      AppOutlinedTextField(
                        controller: fields.value,
                        label: l10n.connectProxyHeaderValue,
                        monospace: true,
                        obscureText: true,
                        enabled: widget.enabled,
                        textInputAction: TextInputAction.next,
                        onChanged: onEdited == null ? null : (_) => onEdited(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacingTokens.xs),
                AppIconButton(
                  icon: Icons.remove_circle_outline,
                  tooltip: l10n.connectProxyHeaderRemove,
                  onPressed:
                      widget.enabled && widget.onRemoveProxyHeader != null
                      ? () => widget.onRemoveProxyHeader!(i)
                      : null,
                ),
              ],
            ),
          ],
          if (widget.proxyHeadersError case final error?) ...[
            const SizedBox(height: AppSpacingTokens.sm),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                error,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacingTokens.sm),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppButton(
              label: l10n.connectProxyHeaderAdd,
              icon: Icons.add,
              style: AppButtonStyle.text,
              onPressed: widget.enabled ? onAdd : null,
            ),
          ),
        ],
        if (widget.clientCertificate case final fields?)
          _ClientCertificateSection(
            fields: fields,
            error: widget.clientCertificateError,
            enabled: widget.enabled,
            now: widget.now,
            onEdited: widget.onEdited,
          ),
      ],
    );
  }
}

/// The Client Certificate: a heading and what it is for, then the checked
/// certificate's subject and expiry, or the picked file's password field,
/// or else a button to choose a file.
class _ClientCertificateSection extends StatelessWidget {
  const _ClientCertificateSection({
    required this.fields,
    required this.error,
    required this.enabled,
    required this.now,
    required this.onEdited,
  });

  final ClientCertificateFields fields;
  final String? error;
  final bool enabled;
  final DateTime now;
  final VoidCallback? onEdited;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final removeButton = AppIconButton(
      icon: Icons.remove_circle_outline,
      tooltip: l10n.connectClientCertificateRemove,
      onPressed: enabled ? fields.onRemove : null,
    );
    // Laid out as the options around it: centred, as in an ExpansionTile.
    return Column(
      children: [
        const SizedBox(height: AppSpacingTokens.lg),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            l10n.connectClientCertificate,
            style: theme.textTheme.titleSmall,
          ),
        ),
        const SizedBox(height: AppSpacingTokens.xs),
        Text(
          l10n.connectClientCertificateHelp,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (fields.certificate case final certificate?) ...[
          const SizedBox(height: AppSpacingTokens.sm),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(certificate.subject, style: theme.textTheme.bodyLarge),
                    Text(
                      clientCertificateValidity(context, certificate, now),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: certificate.isExpiredAt(now)
                            ? theme.colorScheme.error
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacingTokens.xs),
              removeButton,
            ],
          ),
        ] else if (fields.pickedName case final name?) ...[
          const SizedBox(height: AppSpacingTokens.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppOutlinedTextField(
                  controller: fields.password,
                  label: l10n.connectClientCertificatePassword,
                  helper: name,
                  obscureText: true,
                  enabled: enabled,
                  textInputAction: TextInputAction.done,
                  onChanged: onEdited == null ? null : (_) => onEdited!(),
                  onSubmitted: (_) => fields.onUse(),
                ),
              ),
              const SizedBox(width: AppSpacingTokens.xs),
              removeButton,
            ],
          ),
          const SizedBox(height: AppSpacingTokens.sm),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppButton(
              label: l10n.connectClientCertificateUse,
              style: AppButtonStyle.tonal,
              onPressed: enabled ? fields.onUse : null,
            ),
          ),
        ],
        if (error case final error?) ...[
          const SizedBox(height: AppSpacingTokens.sm),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              error,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        ],
        if (!fields.isSet) ...[
          const SizedBox(height: AppSpacingTokens.sm),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppButton(
              label: l10n.connectClientCertificateChoose,
              icon: Icons.upload_file,
              style: AppButtonStyle.text,
              onPressed: enabled ? fields.onChoose : null,
            ),
          ),
        ],
      ],
    );
  }
}
