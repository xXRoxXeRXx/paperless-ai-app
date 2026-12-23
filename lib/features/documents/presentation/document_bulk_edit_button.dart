import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/connection/connection_value.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_menu_button.dart';
import '../../../core/widgets/app_option_picker_sheet.dart';
import '../../../core/widgets/app_snack_bar.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/document.dart';
import '../data/document_metadata.dart';
import '../data/document_update.dart';
import 'document_list_controller.dart';
import 'document_multiselect.dart';
import 'storage_path_options.dart';

enum _BulkAction {
  addTags,
  removeTags,
  setCorrespondent,
  setDocumentType,
  setStoragePath,
}

/// The Edit selected menu of the Document list's multiselect app bar: add
/// or remove tags, set the correspondent, the document type or the storage
/// path of every selected Document. The storage path is offered where the
/// Instance takes it in a bulk edit and the selected Documents share one
/// Library: storage paths go by id, which is only valid in its Library. Each opens a picker sheet; Apply sends the change,
/// dismissing it changes nothing. Hidden when the API Key may change no
/// Document, disabled while a selected Document may not be changed.
class DocumentBulkEditButton extends ConsumerWidget {
  const DocumentBulkEditButton({super.key});

  /// The selected rows among those loaded.
  static List<DocumentRow> _selectedRows(WidgetRef ref) {
    final selected = ref.read(documentMultiselectProvider).selectedIds;
    return [
      for (final row in ref.read(documentListProvider).value?.items ?? [])
        if (selected.contains(row.id)) row,
    ];
  }

  /// The storage paths a bulk edit of [rows] may set: those of their one
  /// Library; empty when they span several Libraries or none exist.
  static List<MetadataItem> _storagePaths(
    Capabilities? caps,
    DocumentMetadata? metadata,
    List<DocumentRow> rows,
  ) {
    if (!(caps?.canBulkEditStoragePath ?? false) || rows.isEmpty) {
      return const [];
    }
    final libraries = {for (final row in rows) row.libraryId};
    if (libraries.length != 1) return const [];
    return storagePathOptions(caps, metadata, libraryId: libraries.single);
  }

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    _BulkAction action,
  ) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final metadata = ref.read(documentMetadataProvider).currentValue;
    if (metadata == null) return;
    final rows = _selectedRows(ref);
    if (rows.isEmpty) return;
    final storagePaths = _storagePaths(
      ref.read(capabilitiesProvider).current,
      metadata,
      rows,
    );
    final libraries = {for (final row in rows) row.libraryId};
    // The Instance looks names up in each Document's Library and creates
    // the missing ones: offer only names every selected Library has.
    List<String> commonNames(List<MetadataItem> Function(DocumentMetadata) of) {
      final perLibrary = [
        for (final library in libraries)
          distinctNames(of(metadata.inLibrary(library))),
      ];
      final common = perLibrary
          .map((names) => names.toSet())
          .reduce((a, b) => a.intersection(b));
      return [
        for (final name in perLibrary.first)
          if (common.contains(name)) name,
      ];
    }

    final (title, hint, options, multiple) = switch (action) {
      _BulkAction.addTags => (
        l10n.documentsAddTags,
        l10n.filterSearchTags,
        commonNames((m) => m.tags),
        true,
      ),
      _BulkAction.removeTags => (
        l10n.documentsRemoveTags,
        l10n.filterSearchTags,
        [
          ...{
            for (final row in rows)
              for (final id in row.tagIds)
                ?metadata.tagName(id, libraryId: row.libraryId),
          },
        ],
        true,
      ),
      _BulkAction.setCorrespondent => (
        l10n.documentsSetCorrespondent,
        l10n.filterSearchCorrespondents,
        commonNames((m) => m.correspondents),
        false,
      ),
      _BulkAction.setDocumentType => (
        l10n.documentsSetDocumentType,
        l10n.filterSearchDocumentTypes,
        commonNames((m) => m.documentTypes),
        false,
      ),
      _BulkAction.setStoragePath => (
        l10n.documentsSetStoragePath,
        l10n.filterSearchStoragePaths,
        distinctNames(storagePaths),
        false,
      ),
    };

    final picked = await showAppBottomSheet<Set<String>>(
      context,
      builder: (context, scroll) => AppOptionPickerSheet(
        title: title,
        searchHint: hint,
        options: options,
        selected: const {},
        multiple: multiple,
        startUnpicked: true,
        noneLabel: l10n.editNone,
        actionLabel: l10n.documentsBulkApply,
        scroll: scroll,
      ),
    );
    // The selection may have ended while the sheet was open.
    if (!context.mounted) return;
    if (picked == null || (multiple && picked.isEmpty)) return;

    final edit = switch (action) {
      _BulkAction.addTags => DocumentBulkEdit(addTags: picked.toList()),
      _BulkAction.removeTags => DocumentBulkEdit(removeTags: picked.toList()),
      _BulkAction.setCorrespondent => DocumentBulkEdit(
        correspondent: MetadataChange(picked.firstOrNull),
      ),
      _BulkAction.setDocumentType => DocumentBulkEdit(
        documentType: MetadataChange(picked.firstOrNull),
      ),
      _BulkAction.setStoragePath => DocumentBulkEdit(
        storagePath: StoragePathChange(switch (picked.firstOrNull) {
          final name? => storagePaths.firstWhere((p) => p.name == name).id,
          null => null,
        }),
      ),
    };

    String message;
    try {
      final result = await ref
          .read(documentMultiselectProvider.notifier)
          .editSelected(edit);
      if (result == null) return;
      message = result.allSucceeded
          ? l10n.documentsBulkEdited(result.succeeded.length)
          : l10n.documentsBulkEditPartialFailure(
              result.failed.length,
              result.succeeded.length + result.failed.length,
              result.failure != null
                  ? errorText(l10n, result.failure!)
                  : result.firstError ?? '',
            );
    } catch (error) {
      message = l10n.documentsBulkEditFailed(errorText(l10n, error));
    }
    if (messenger.mounted) {
      showAppSnackBar(messenger, message);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final caps = ref.watch(capabilitiesProvider).current;
    if (!(caps?.canBulkEdit ?? false)) return const SizedBox.shrink();
    final multiselect = ref.watch(documentMultiselectProvider);
    final rows = ref.watch(documentListProvider.select((s) => s.value?.items));
    final metadata = ref.watch(documentMetadataProvider).currentValue;
    final metadataLoaded = metadata != null;
    final selectedEditable =
        multiselect.isActive &&
        multiselect.selectedIds.every(
          (id) =>
              rows?.any(
                (row) =>
                    row.id == id &&
                    caps!.canBulkEditDocument(
                      libraryId: row.libraryId,
                      userCanChange: row.userCanChange,
                    ),
              ) ??
              false,
        );

    return AppActionMenuButton<_BulkAction>(
      icon: Icons.edit_outlined,
      tooltip: l10n.documentsEditSelected,
      enabled: !multiselect.isBusy && selectedEditable && metadataLoaded,
      options: [
        AppMenuOption(
          value: _BulkAction.addTags,
          label: l10n.documentsAddTags,
          icon: Icons.new_label_outlined,
        ),
        AppMenuOption(
          value: _BulkAction.removeTags,
          label: l10n.documentsRemoveTags,
          icon: Icons.label_off_outlined,
        ),
        AppMenuOption(
          value: _BulkAction.setCorrespondent,
          label: l10n.documentsSetCorrespondent,
          icon: Icons.person_outline,
        ),
        AppMenuOption(
          value: _BulkAction.setDocumentType,
          label: l10n.documentsSetDocumentType,
          icon: Icons.category_outlined,
        ),
        if (_storagePaths(caps, metadata, [
          for (final row in rows ?? const <DocumentRow>[])
            if (multiselect.selectedIds.contains(row.id)) row,
        ]).isNotEmpty)
          AppMenuOption(
            value: _BulkAction.setStoragePath,
            label: l10n.documentsSetStoragePath,
            icon: Icons.account_tree_outlined,
          ),
      ],
      onSelected: (action) => _run(context, ref, action),
    );
  }
}
