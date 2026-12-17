import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_bottom_actions.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_outlined_text_field.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_switch_list_item.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'watched_folders_controller.dart';

/// What the user chose in the device tag sheet: the tag the folder's
/// uploads carry, or null for none.
typedef DeviceTagChoice = ({DeviceTag? tag});

/// Opens the device tag sheet for the folder [folderName]: a switch that
/// tags every upload from the folder, off unless [current] is set, and the
/// tag's name, [suggestedName] unless [current] names one. When [adding],
/// it is the last step of adding the folder, titled after it, with Add.
///
/// Switching on makes the tag ready on the Instance first (on Paperless-ngx
/// an existing tag of that name, else a new one when the user may add
/// tags); when that cannot be, the sheet stays open and says why.
/// Completes with the choice, or null when dismissed.
Future<DeviceTagChoice?> showDeviceTagSheet(
  BuildContext context, {
  required String folderName,
  required String suggestedName,
  DeviceTag? current,
  bool adding = false,
}) async {
  DeviceTagChoice? choice;
  await showCompactAppBottomSheet(
    context,
    builder: (context) => _DeviceTagForm(
      folderName: folderName,
      suggestedName: suggestedName,
      current: current,
      adding: adding,
      onDone: (done) => choice = done,
    ),
  );
  return choice;
}

class _DeviceTagForm extends ConsumerStatefulWidget {
  const _DeviceTagForm({
    required this.folderName,
    required this.suggestedName,
    required this.current,
    required this.adding,
    required this.onDone,
  });

  final String folderName;
  final String suggestedName;
  final DeviceTag? current;
  final bool adding;
  final void Function(DeviceTagChoice choice) onDone;

  @override
  ConsumerState<_DeviceTagForm> createState() => _DeviceTagFormState();
}

class _DeviceTagFormState extends ConsumerState<_DeviceTagForm> {
  late final _name = TextEditingController(
    text: widget.current?.name ?? widget.suggestedName,
  );
  late var _on = widget.current != null;
  var _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _finish(DeviceTag? tag) {
    widget.onDone((tag: tag));
    Navigator.of(context).pop();
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (!_on) return _finish(null);
    final name = _name.text.trim();
    if (name.isEmpty) return;
    // Nothing changed: the tag stays as it is.
    if (widget.current case final current?
        when !current.missing && current.name == name) {
      return _finish(current);
    }
    final l10n = AppLocalizations.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(watchedFoldersProvider.notifier)
          .setUpDeviceTag(name);
      if (!mounted) return;
      switch (result) {
        case DeviceTagReady(:final tag):
          _finish(tag);
        case DeviceTagNotAllowed():
          setState(() {
            _saving = false;
            _error = l10n.watchedFolderDeviceTagNotAllowed(name);
          });
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = errorText(l10n, error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final canAdd = ref.read(watchedFoldersProvider.notifier).canAddDeviceTags;
    final missing = widget.current?.missing ?? false;
    final helper = missing
        ? l10n.watchedFolderDeviceTagMissing(widget.current!.name)
        : canAdd
        ? null
        : l10n.watchedFolderDeviceTagExistingOnly;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacingTokens.lg),
          child: Semantics(
            header: true,
            child: Text(
              widget.adding
                  ? l10n.watchedFolderSetupTitle(widget.folderName)
                  : l10n.watchedFolderDeviceTagTitle,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
        ),
        const SizedBox(height: AppSpacingTokens.sm),
        Padding(
          padding: listPagePadding,
          child: AppSegmentedList(
            children: [
              AppSwitchListItem(
                title: l10n.watchedFolderDeviceTagSwitch,
                subtitle: l10n.watchedFolderDeviceTagSwitchSubtitle,
                leadingIcon: Icons.sell_outlined,
                value: _on,
                onChanged: _saving
                    ? null
                    : (on) => setState(() {
                        _on = on;
                        _error = null;
                      }),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacingTokens.md),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacingTokens.lg),
          child: AppOutlinedTextField(
            controller: _name,
            label: l10n.watchedFolderDeviceTagName,
            helper: helper,
            error: _error,
            enabled: _on && !_saving,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
          ),
        ),
        const SizedBox(height: AppSpacingTokens.md),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _name,
          builder: (context, value, _) => AppBottomActions(
            children: [
              AppButton(
                label: widget.adding
                    ? l10n.watchedFolderAddAction
                    : l10n.watchedFolderDeviceTagSave,
                onPressed: !_saving && (!_on || value.text.trim().isNotEmpty)
                    ? _submit
                    : null,
              ),
              AppButton(
                label: l10n.cancel,
                style: AppButtonStyle.text,
                onPressed: _saving ? null : () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
