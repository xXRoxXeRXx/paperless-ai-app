import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/capabilities/capabilities_text.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/upload/document_picker.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_check_list_item.dart';
import '../../../core/widgets/app_date_range_picker.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_input_chip.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_menu_button.dart';
import '../../../core/widgets/app_menu_chip.dart';
import '../../../core/widgets/app_section_heading.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../connection/presentation/capabilities_state_view.dart';
import '../../documents/data/document_metadata.dart';
import '../../documents/presentation/document_list_controller.dart';
import '../../scan/presentation/scan_capture.dart';
import 'upload_controller.dart';

/// The upload form: the chosen files, optional metadata and the target
/// Library, then each file's progress and result.
///
/// Files arrive through `uploadEntryProvider` from any source, or from the
/// file picker on this screen. Opening the screen checks the Processing
/// Status of earlier uploads again.
class UploadScreen extends ConsumerStatefulWidget {
  const UploadScreen({super.key});

  @override
  ConsumerState<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends ConsumerState<UploadScreen> {
  @override
  void initState() {
    super.initState();
    unawaited(ref.read(uploadControllerProvider.notifier).checkStatusNow());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.uploadTitle)),
      body: SafeArea(
        child: CapabilitiesStateView(
          builder: (context, caps) {
            final reason = unavailableReasonText(
              l10n,
              caps.upload,
              missingPermission: l10n.accessUploadMissingPermission,
            );
            if (reason != null) {
              return AppStateView(
                icon: Icons.block,
                title: l10n.uploadTitle,
                message: reason,
              );
            }
            return _UploadBody(capabilities: caps);
          },
        ),
      ),
    );
  }
}

class _UploadBody extends ConsumerStatefulWidget {
  const _UploadBody({required this.capabilities});

  final Capabilities capabilities;

  @override
  ConsumerState<_UploadBody> createState() => _UploadBodyState();
}

class _UploadBodyState extends ConsumerState<_UploadBody> {
  final _title = TextEditingController();
  DateTime? _created;
  final Set<int> _tagIds = {};
  int? _correspondentId;
  int? _documentTypeId;
  int? _libraryId;

  UploadController get _controller =>
      ref.read(uploadControllerProvider.notifier);

  @override
  void initState() {
    super.initState();
    _libraryId = widget.capabilities.uploadLibraries.firstOrNull?.id;
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickFiles() async {
    final files = await ref.read(documentPickerProvider).pick();
    if (mounted) _controller.addFiles(files);
  }

  Future<void> _pickDate() async {
    final picked = await showAppDatePicker(context, initial: _created);
    if (picked != null && mounted) setState(() => _created = picked);
  }

  Future<void> _pickTags(List<MetadataItem> tags) => showAppBottomSheet(
    context,
    builder: (context, scroll) => StatefulBuilder(
      builder: (context, setSheetState) => ListView(
        controller: scroll,
        children: [
          for (final tag in tags)
            AppCheckListItem(
              title: tag.name,
              checked: _tagIds.contains(tag.id),
              onChanged: (checked) {
                setState(
                  () => checked ? _tagIds.add(tag.id) : _tagIds.remove(tag.id),
                );
                setSheetState(() {});
              },
            ),
        ],
      ),
    ),
  );

  void _selectLibrary(int? id) => setState(() {
    if (id == _libraryId) return;
    _libraryId = id;
    // Metadata ids belong to one Library.
    _tagIds.clear();
    _correspondentId = null;
    _documentTypeId = null;
  });

  Future<void> _upload() => _controller.uploadAll(
    UploadMetadata(
      title: _title.text,
      created: _created,
      tagIds: _tagIds.toList(),
      correspondentId: _correspondentId,
      documentTypeId: _documentTypeId,
      libraryId: _libraryId,
    ),
  );

  void _done() {
    _controller.clearFinished();
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(uploadControllerProvider);
    final showForm = session.draft.isNotEmpty || session.items.isEmpty;

    final list = ListView(
      padding: const EdgeInsets.all(AppSpacingTokens.lg),
      children: [
        if (session.items.isNotEmpty) ...[
          AppSectionHeading(l10n.uploadResultsHeading),
          for (final item in session.items) _UploadItemCard(item: item),
        ],
        if (showForm) ...[
          AppSectionHeading(l10n.uploadFilesHeading),
          if (session.draft.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacingTokens.md),
              child: Text(l10n.uploadNoFiles),
            ),
          for (final file in session.draft)
            AppCard(
              padded: false,
              child: AppListItem(
                leadingIcon: _fileIcon(file),
                title: file.name,
                trailing: AppIconButton(
                  icon: Icons.close,
                  tooltip: l10n.uploadRemoveFile,
                  onPressed: () => _controller.removeFile(file),
                ),
              ),
            ),
          AppButton(
            label: l10n.uploadChooseFiles,
            icon: Icons.attach_file,
            style: AppButtonStyle.outlined,
            onPressed: _pickFiles,
          ),
          const SizedBox(height: AppSpacingTokens.sm),
          AppButton(
            label: l10n.uploadScan,
            icon: Icons.document_scanner_outlined,
            style: AppButtonStyle.outlined,
            onPressed: () => startScan(context, ref),
          ),
          if (session.draft.isNotEmpty) ..._details(l10n),
        ],
      ],
    );

    // The main actions stay in reach below the scrolling content.
    final List<Widget> actions;
    if (session.draft.isNotEmpty) {
      actions = [
        AppButton(
          key: const Key('upload-start'),
          label: l10n.uploadStart(session.draft.length),
          icon: Icons.upload,
          onPressed: _upload,
        ),
      ];
    } else if (session.items.isNotEmpty) {
      actions = [
        AppButton(
          label: l10n.uploadMore,
          icon: Icons.attach_file,
          style: AppButtonStyle.outlined,
          onPressed: _pickFiles,
        ),
        const SizedBox(height: AppSpacingTokens.sm),
        AppButton(label: l10n.uploadDone, onPressed: _done),
      ];
    } else {
      actions = const [];
    }
    return Column(
      children: [
        Expanded(child: list),
        if (actions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacingTokens.lg,
              AppSpacingTokens.sm,
              AppSpacingTokens.lg,
              AppSpacingTokens.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: actions,
            ),
          ),
      ],
    );
  }

  /// Title, date, Library, tags, correspondent and document type. The
  /// metadata choices appear only when the key may read them.
  List<Widget> _details(AppLocalizations l10n) {
    final caps = widget.capabilities;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final metadata = caps.canRead
        ? (ref.watch(documentMetadataProvider).value ?? DocumentMetadata.empty)
              .inLibrary(_libraryId)
        : DocumentMetadata.empty;
    final created = _created;
    return [
      AppSectionHeading(l10n.uploadDetailsHeading),
      TextField(
        controller: _title,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(labelText: l10n.uploadTitleLabel),
      ),
      AppListItem(
        inset: false,
        leadingIcon: Icons.event_outlined,
        title: l10n.uploadDateLabel,
        subtitle: created == null
            ? l10n.uploadNotSet
            : DateFormat.yMMMd(locale).format(created),
        trailing: created == null
            ? null
            : AppIconButton(
                icon: Icons.close,
                tooltip: l10n.uploadClearDate,
                onPressed: () => setState(() => _created = null),
              ),
        onTap: _pickDate,
      ),
      if (caps.hasLibraries && caps.uploadLibraries.isNotEmpty)
        _ChoiceRow(
          label: l10n.uploadLibraryLabel,
          child: AppMenuChip<int?>(
            icon: Icons.folder_copy_outlined,
            tooltip: l10n.uploadLibraryLabel,
            options: [
              for (final library in caps.uploadLibraries)
                AppMenuOption(value: library.id, label: library.name),
            ],
            selected: _libraryId,
            onSelected: _selectLibrary,
          ),
        ),
      if (metadata.tags.isNotEmpty) ...[
        AppListItem(
          inset: false,
          leadingIcon: Icons.sell_outlined,
          title: l10n.uploadTagsLabel,
          subtitle: _tagIds.isEmpty ? l10n.uploadNotSet : null,
          trailingIcon: Icons.chevron_right,
          onTap: () => _pickTags(metadata.tags),
        ),
        Wrap(
          spacing: AppSpacingTokens.sm,
          children: [
            for (final tag in metadata.tags)
              if (_tagIds.contains(tag.id))
                AppInputChip(
                  label: tag.name,
                  removeTooltip: l10n.filterRemove,
                  onRemoved: () => setState(() => _tagIds.remove(tag.id)),
                ),
          ],
        ),
      ],
      if (metadata.correspondents.isNotEmpty)
        _ChoiceRow(
          label: l10n.uploadCorrespondentLabel,
          child: _MetadataChip(
            icon: Icons.person_outline,
            label: l10n.uploadCorrespondentLabel,
            items: metadata.correspondents,
            selected: _correspondentId,
            onSelected: (id) => setState(() => _correspondentId = id),
          ),
        ),
      if (metadata.documentTypes.isNotEmpty)
        _ChoiceRow(
          label: l10n.uploadDocumentTypeLabel,
          child: _MetadataChip(
            icon: Icons.category_outlined,
            label: l10n.uploadDocumentTypeLabel,
            items: metadata.documentTypes,
            selected: _documentTypeId,
            onSelected: (id) => setState(() => _documentTypeId = id),
          ),
        ),
    ];
  }
}

IconData _fileIcon(UploadFile file) => file.mimeType == 'application/pdf'
    ? Icons.picture_as_pdf_outlined
    : Icons.image_outlined;

/// A label with a choice next to it.
class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacingTokens.xs),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        Flexible(child: child),
      ],
    ),
  );
}

/// A single choice of a correspondent or document type, or none.
class _MetadataChip extends StatelessWidget {
  const _MetadataChip({
    required this.icon,
    required this.label,
    required this.items,
    required this.selected,
    required this.onSelected,
  });

  final IconData icon;
  final String label;
  final List<MetadataItem> items;
  final int? selected;
  final ValueChanged<int?> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppMenuChip<int?>(
      icon: icon,
      tooltip: label,
      options: [
        AppMenuOption(value: null, label: l10n.uploadNone),
        for (final item in items)
          AppMenuOption(value: item.id, label: item.name),
      ],
      selected: selected,
      onSelected: onSelected,
    );
  }
}

/// One sent file: progress while sending, then its result, a retry when
/// it failed, and the way to the Document once it is ready.
class _UploadItemCard extends ConsumerWidget {
  const _UploadItemCard({required this.item});

  final UploadItem item;

  String _statusText(AppLocalizations l10n) {
    if (item.sending) {
      return l10n.uploadSending((item.progress * 100).round());
    }
    final error = item.error;
    if (error != null) return errorText(l10n, error);
    return switch (item.result) {
      null => l10n.uploadWaiting,
      UploadStored() => switch (item.status) {
        ProcessingStatus.processed => l10n.uploadProcessed,
        ProcessingStatus.failed => l10n.uploadProcessingFailed,
        ProcessingStatus.skipped => l10n.uploadProcessingSkipped,
        null => item.tracking ? l10n.uploadProcessing : l10n.uploadStored,
      },
      UploadDuplicate() => l10n.uploadDuplicate,
      UploadRejected(:final reason?) => l10n.uploadRejectedReason(reason),
      UploadRejected() => l10n.uploadRejected,
      UploadFailed() => l10n.uploadFailed,
      UploadForwarded() => l10n.uploadForwarded,
    };
  }

  /// The Document to open: a processed upload, or the one that already
  /// held a duplicate.
  int? get _openableId => switch (item.result) {
    UploadStored(:final documentId)
        when item.status == ProcessingStatus.processed =>
      documentId,
    UploadDuplicate(:final documentId) => documentId,
    _ => null,
  };

  IconData get _icon {
    if (item.sending || item.waiting || item.processing) {
      return Icons.hourglass_top;
    }
    if (item.error != null) return Icons.error_outline;
    return switch (item.result) {
      UploadStored() when item.status == ProcessingStatus.failed =>
        Icons.error_outline,
      UploadStored() when item.status == ProcessingStatus.skipped =>
        Icons.warning_amber_outlined,
      UploadRejected() || UploadFailed() => Icons.error_outline,
      UploadDuplicate() => Icons.content_copy_outlined,
      UploadForwarded() => Icons.cloud_upload_outlined,
      _ => Icons.check_circle_outline,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(uploadControllerProvider.notifier);
    final openable = _openableId;
    final colors = Theme.of(context).colorScheme;
    final failed =
        item.error != null ||
        item.result is UploadRejected ||
        item.result is UploadFailed ||
        item.status == ProcessingStatus.failed;
    return AppCard(
      padded: false,
      child: AppListItem(
        leadingIcon: _icon,
        leadingIconColor: failed ? colors.error : null,
        title: item.file.name,
        subtitle: _statusText(l10n),
        isThreeLine: true,
        below: item.sending
            ? Padding(
                padding: const EdgeInsets.only(top: AppSpacingTokens.sm),
                child: LinearProgressIndicator(value: item.progress),
              )
            : openable == null
            ? null
            : Align(
                alignment: AlignmentDirectional.centerStart,
                child: AppButton(
                  label: l10n.uploadOpenDocument,
                  style: AppButtonStyle.text,
                  onPressed: () =>
                      context.push(AppRoutes.documentDetail(openable)),
                ),
              ),
        trailing: item.canRetry
            ? AppButton(
                label: l10n.tryAgain,
                style: AppButtonStyle.text,
                onPressed: () => controller.retry(item.id),
              )
            : null,
      ),
    );
  }
}
