import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_bottom_actions.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_choice_list_item.dart';
import '../../../core/widgets/app_outlined_text_field.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_snack_bar.dart';
import '../../../core/widgets/app_switch_list_item.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/document_query.dart';
import '../data/saved_view.dart';
import 'saved_views_controller.dart';

/// Opens the Save as view sheet for the Document list's [query]: a name,
/// and on Paperless-AI whether the view goes in the navigation and the
/// Library it is shared with. Once saved, the sheet closes, the new view
/// is open and a snackbar says so; on failure the sheet stays open with
/// the reason.
Future<void> showSaveViewSheet(BuildContext context, DocumentQuery query) =>
    showCompactAppBottomSheet(
      context,
      builder: (context) => _SavedViewForm(query: query),
    );

/// Opens the Rename view sheet for [view]: its name only.
Future<void> showRenameViewSheet(BuildContext context, SavedView view) =>
    showCompactAppBottomSheet(
      context,
      builder: (context) => _SavedViewForm(view: view),
    );

/// Saves [query] as a new view, or renames [view].
class _SavedViewForm extends ConsumerStatefulWidget {
  const _SavedViewForm({this.query, this.view})
    : assert((query == null) != (view == null));

  final DocumentQuery? query;
  final SavedView? view;

  @override
  ConsumerState<_SavedViewForm> createState() => _SavedViewFormState();
}

/// The Share with choice that keeps a view to the user: Library ids are
/// positive.
const _notShared = 0;

class _SavedViewFormState extends ConsumerState<_SavedViewForm> {
  late final _name = TextEditingController(text: widget.view?.name ?? '');
  var _pinned = false;
  int? _libraryId;
  var _saving = false;
  String? _error;

  bool get _renaming => widget.view != null;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _name.text.trim();
    if (name.isEmpty || _saving) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    final actions = ref.read(savedViewActionsProvider);
    try {
      final String message;
      if (widget.view case final view?) {
        if (name != view.name) await actions.rename(view, name);
        message = l10n.savedViewRenamed(name);
      } else {
        final saved = await actions.save(
          SavedViewDraft(
            name: name,
            query: widget.query!,
            pinned: _pinned,
            libraryId: _libraryId,
          ),
        );
        message = l10n.savedViewSaved(saved.name);
      }
      // Gone already when the user left the Account meanwhile.
      if (mounted) navigator.pop();
      showAppSnackBar(messenger, message);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = switch (error) {
          // The Instance's own words are never shown as they are.
          BadRequestError() => l10n.savedViewNameRefused,
          _ => errorText(l10n, error),
        };
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final caps = ref.watch(capabilitiesProvider).current;
    final canPin = caps?.savedViewRights.pin ?? false;
    // Only Paperless-AI has Libraries to share a view with.
    final libraries = caps?.hasLibraries ?? false
        ? caps!.libraries
        : const <Library>[];
    final options = [
      if (!_renaming && canPin)
        AppSwitchListItem(
          title: l10n.savedViewPin,
          leadingIcon: Icons.push_pin_outlined,
          value: _pinned,
          onChanged: _saving
              ? null
              : (pinned) => setState(() => _pinned = pinned),
        ),
      if (!_renaming && libraries.isNotEmpty)
        AppChoiceListItem<int>(
          title: l10n.savedViewShareWith,
          tooltip: l10n.savedViewShareWith,
          leadingIcon: Icons.group_outlined,
          choices: [_notShared, for (final library in libraries) library.id],
          label: (id) => id == _notShared
              ? l10n.savedViewNotShared
              : libraries.firstWhere((l) => l.id == id).name,
          value: _libraryId ?? _notShared,
          enabled: !_saving,
          onSelected: (id) =>
              setState(() => _libraryId = id == _notShared ? null : id),
        ),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacingTokens.lg),
          child: Semantics(
            header: true,
            child: Text(
              _renaming ? l10n.savedViewRenameTitle : l10n.savedViewSave,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
        ),
        const SizedBox(height: AppSpacingTokens.md),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacingTokens.lg),
          child: AppOutlinedTextField(
            controller: _name,
            label: l10n.savedViewName,
            error: _error,
            autofocus: true,
            enabled: !_saving,
            maxLength: SavedViewDraft.maxNameLength,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
          ),
        ),
        if (options.isNotEmpty) ...[
          const SizedBox(height: AppSpacingTokens.sm),
          Padding(
            padding: listPagePadding,
            child: AppSegmentedList(children: options),
          ),
        ],
        const SizedBox(height: AppSpacingTokens.md),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _name,
          builder: (context, value, _) => AppBottomActions(
            children: [
              AppButton(
                label: _renaming
                    ? l10n.savedViewRename
                    : l10n.savedViewSaveAction,
                onPressed: value.text.trim().isNotEmpty && !_saving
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
