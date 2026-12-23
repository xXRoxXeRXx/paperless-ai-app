import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_outlined_text_field.dart';
import '../../../core/widgets/app_section_heading.dart';
import '../../../core/widgets/app_selectable_area.dart';
import '../../../core/widgets/app_sheet_layout.dart';
import '../../../core/widgets/app_snack_bar.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../core/widgets/app_tonal_icon.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/document_note.dart';
import 'document_detail_controller.dart';
import 'document_notes_controller.dart';

/// The content of the Notes sheet of one Document: an optional multiline
/// composer (when the Capabilities allow adding notes to the Document's
/// Library) with Add note pinned below, and the existing notes newest first
/// with selectable text and per-note delete (when permitted).
class DocumentNotesSheet extends ConsumerStatefulWidget {
  const DocumentNotesSheet({super.key, required this.documentId, this.scroll});

  final int documentId;

  /// The sheet's scroll controller, so dragging the rows also drags the
  /// sheet.
  final ScrollController? scroll;

  @override
  ConsumerState<DocumentNotesSheet> createState() => _DocumentNotesSheetState();
}

class _DocumentNotesSheetState extends ConsumerState<DocumentNotesSheet> {
  final _text = TextEditingController();
  var _busy = false;

  DocumentNotesController get _controller =>
      ref.read(documentNotesProvider(widget.documentId).notifier);

  @override
  void initState() {
    super.initState();
    _text.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _text
      ..removeListener(_onTextChanged)
      ..dispose();
    super.dispose();
  }

  void _onTextChanged() => setState(() {});

  void _show(ScaffoldMessengerState messenger, String message) {
    if (messenger.mounted) {
      showAppSnackBar(messenger, message);
    }
  }

  Future<void> _run(
    Future<void> Function() action, {
    required String done,
    required String Function(String reason) failed,
  }) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await action();
      _show(messenger, done);
    } catch (error) {
      _show(messenger, failed(errorText(l10n, error)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add() async {
    final trimmed = _text.text.trim();
    if (trimmed.isEmpty || _busy) return;
    final l10n = AppLocalizations.of(context);
    await _run(
      () async {
        await _controller.add(trimmed);
        if (mounted) _text.clear();
      },
      done: l10n.notesAdded,
      failed: l10n.notesAddFailed,
    );
  }

  Future<void> _delete(DocumentNote note) async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final confirmed = await showAppConfirmDialog(
      context,
      title: l10n.notesDeleteConfirmTitle,
      body: l10n.notesDeleteConfirmBody,
      confirmLabel: l10n.detailDelete,
      icon: Icons.delete_outline,
    );
    if (!confirmed || !mounted) return;
    await _run(
      () => _controller.delete(note.id),
      done: l10n.notesDeleted,
      failed: l10n.notesDeleteFailed,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final caps = ref.watch(capabilitiesProvider).current;
    final detail = ref.watch(documentDetailProvider(widget.documentId));
    final canAddNote =
        detail.hasValue &&
        (caps?.canAddNote(
              libraryId: detail.value!.libraryId,
              userCanChange: detail.value!.userCanChange,
            ) ??
            false);
    final notes = ref.watch(documentNotesProvider(widget.documentId));

    return AppSheetLayout(
      title: l10n.notesTitle,
      scroll: widget.scroll,
      actions: [
        if (canAddNote)
          AppButton(
            label: l10n.notesAdd,
            icon: Icons.add,
            onPressed: _busy || notes.isLoading || _text.text.trim().isEmpty
                ? null
                : _add,
          ),
      ],
      children: [
        if (canAddNote) ...[
          AppSectionHeading(l10n.notesNewSection),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacingTokens.xs,
            ),
            child: AppOutlinedTextField(
              controller: _text,
              label: l10n.notesFieldLabel,
              hint: l10n.notesFieldHint,
              enabled: !_busy,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              minLines: 2,
              maxLines: 5,
              maxLength: DocumentNote.maxLength,
            ),
          ),
          AppSectionHeading(l10n.notesTitle),
        ] else
          const SizedBox(height: AppSpacingTokens.md),
        ...switch (notes) {
          AsyncValue(:final value?) when value.isEmpty => [
            AppStateView(
              icon: Icons.sticky_note_2_outlined,
              title: l10n.notesEmptyTitle,
              message: l10n.notesEmptyBody,
            ),
          ],
          AsyncValue(:final value?) => appListSegments([
            for (final note in value)
              _NoteRow(
                note: note,
                canDelete:
                    caps?.canDeleteNote(
                      noteCanDelete: note.canDelete,
                      userCanChange: detail.value?.userCanChange,
                    ) ??
                    false,
                enabled: !_busy,
                onDelete: () => _delete(note),
              ),
          ]),
          AsyncValue(:final error?) => [
            AppStateView.error(
              title: l10n.notesLoadFailed,
              message: errorText(l10n, error),
              actionLabel: l10n.tryAgain,
              onAction: () =>
                  ref.invalidate(documentNotesProvider(widget.documentId)),
            ),
          ],
          _ => [const AppStateView.loading()],
        },
      ],
    );
  }
}

/// One Document note: timestamp and author above selectable note text, with a
/// delete icon button when permitted.
class _NoteRow extends StatelessWidget {
  const _NoteRow({
    required this.note,
    required this.canDelete,
    required this.enabled,
    required this.onDelete,
  });

  final DocumentNote note;
  final bool canDelete;
  final bool enabled;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final timestamp = DateFormat.yMMMd(locale)
        .add_jm()
        .format(note.createdAt.toLocal());
    final author = note.author;
    return AppListItem(
      leading: const AppListLeading.tonalIcon(
        Icons.sticky_note_2_outlined,
        tone: AppIconTone.primary,
      ),
      overline: author != null ? timestamp : null,
      title: author ?? timestamp,
      below: Padding(
        padding: const EdgeInsets.only(top: AppSpacingTokens.xs),
        child: AppSelectableArea(
          child: Text(
            note.text,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
      trailing: canDelete
          ? AppListTrailing.widget(
              AppIconButton(
                tooltip: l10n.notesDelete,
                icon: Icons.delete_outline,
                onPressed: enabled ? onDelete : null,
              ),
            )
          : null,
    );
  }
}
