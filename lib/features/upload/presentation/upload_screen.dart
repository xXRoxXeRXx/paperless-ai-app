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

  /// Everything but the title, which [_title] holds while it is typed.
  var _metadata = const UploadMetadata();

  UploadController get _controller =>
      ref.read(uploadControllerProvider.notifier);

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
    final picked = await showAppDatePicker(context, initial: _metadata.created);
    if (picked != null && mounted) {
      setState(() => _metadata = _metadata.copyWith(created: picked));
    }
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
              checked: _metadata.tagIds.contains(tag.id),
              onChanged: (checked) {
                checked ? _addTag(tag.id) : _removeTag(tag.id);
                setSheetState(() {});
              },
            ),
        ],
      ),
    ),
  );

  void _addTag(int id) => setState(
    () => _metadata = _metadata.copyWith(tagIds: [..._metadata.tagIds, id]),
  );

  void _removeTag(int id) => setState(
    () => _metadata = _metadata.copyWith(
      tagIds: [
        for (final t in _metadata.tagIds)
          if (t != id) t,
      ],
    ),
  );

  void _selectLibrary(int? id) =>
      setState(() => _metadata = _metadata.inLibrary(id));

  Future<void> _upload() =>
      _controller.uploadAll(_metadata.copyWith(title: _title.text));

  void _done() {
    _controller.clearFinished();
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final form = ref.watch(uploadControllerProvider);
    final showForm = form.draft.isNotEmpty || form.items.isEmpty;

    final list = ListView(
      padding: const EdgeInsets.all(AppSpacingTokens.lg),
      children: [
        if (form.items.isNotEmpty) ...[
          AppSectionHeading(l10n.uploadResultsHeading),
          for (final item in form.items) _UploadItemCard(item: item),
        ],
        if (showForm) ...[
          AppSectionHeading(l10n.uploadFilesHeading),
          if (form.draft.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacingTokens.md),
              child: Text(l10n.uploadNoFiles),
            ),
          for (final file in form.draft)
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
          if (form.draft.isNotEmpty) ..._details(l10n),
        ],
      ],
    );

    // The main actions stay in reach below the scrolling content.
    final List<Widget> actions;
    if (form.draft.isNotEmpty) {
      actions = [
        AppButton(
          key: const Key('upload-start'),
          label: l10n.uploadStart(form.draft.length),
          icon: Icons.upload,
          onPressed: _upload,
        ),
      ];
    } else if (form.items.isNotEmpty) {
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
              .inLibrary(_metadata.libraryId)
        : DocumentMetadata.empty;
    final created = _metadata.created;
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
                onPressed: () => setState(
                  () => _metadata = _metadata.copyWith(created: null),
                ),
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
              AppMenuOption(value: null, label: l10n.uploadLibraryDefault),
              for (final library in caps.uploadLibraries)
                AppMenuOption(value: library.id, label: library.name),
            ],
            selected: _metadata.libraryId,
            onSelected: _selectLibrary,
          ),
        ),
      if (metadata.tags.isNotEmpty) ...[
        AppListItem(
          inset: false,
          leadingIcon: Icons.sell_outlined,
          title: l10n.uploadTagsLabel,
          subtitle: _metadata.tagIds.isEmpty ? l10n.uploadNotSet : null,
          trailingIcon: Icons.chevron_right,
          onTap: () => _pickTags(metadata.tags),
        ),
        Wrap(
          spacing: AppSpacingTokens.sm,
          children: [
            for (final tag in metadata.tags)
              if (_metadata.tagIds.contains(tag.id))
                AppInputChip(
                  label: tag.name,
                  removeTooltip: l10n.filterRemove,
                  onRemoved: () => _removeTag(tag.id),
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
            selected: _metadata.correspondentId,
            onSelected: (id) => setState(
              () => _metadata = _metadata.copyWith(correspondentId: id),
            ),
          ),
        ),
      if (metadata.documentTypes.isNotEmpty)
        _ChoiceRow(
          label: l10n.uploadDocumentTypeLabel,
          child: _MetadataChip(
            icon: Icons.category_outlined,
            label: l10n.uploadDocumentTypeLabel,
            items: metadata.documentTypes,
            selected: _metadata.documentTypeId,
            onSelected: (id) => setState(
              () => _metadata = _metadata.copyWith(documentTypeId: id),
            ),
          ),
        ),
    ];
  }
}

IconData _fileIcon(UploadFile file) =>
    file.isPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined;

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

  String _statusText(AppLocalizations l10n) => switch (item.stage) {
    UploadStage.waiting => l10n.uploadWaiting,
    UploadStage.sending => l10n.uploadSending((item.progress * 100).round()),
    UploadStage.processing => l10n.uploadProcessing,
    UploadStage.stored => l10n.uploadStored,
    UploadStage.processed => l10n.uploadProcessed,
    UploadStage.processingFailed => l10n.uploadProcessingFailed,
    UploadStage.processingSkipped => l10n.uploadProcessingSkipped,
    UploadStage.statusUnknown => l10n.uploadStatusUnknown,
    UploadStage.duplicate => l10n.uploadDuplicate,
    UploadStage.rejected => switch (item.result) {
      UploadRejected(:final reason?) => l10n.uploadRejectedReason(reason),
      _ => l10n.uploadRejected,
    },
    UploadStage.failed => switch (item.error) {
      final error? => errorText(l10n, error),
      null => l10n.uploadFailed,
    },
    UploadStage.forwarded => l10n.uploadForwarded,
  };

  /// The Document to open: a processed upload, or the one that already
  /// held a duplicate.
  int? get _openableId => switch (item.result) {
    UploadStored(:final documentId) when item.stage == UploadStage.processed =>
      documentId,
    UploadDuplicate(:final documentId) => documentId,
    _ => null,
  };

  IconData get _icon => switch (item.stage) {
    UploadStage.waiting ||
    UploadStage.sending ||
    UploadStage.processing => Icons.hourglass_top,
    UploadStage.processingSkipped => Icons.warning_amber_outlined,
    UploadStage.duplicate => Icons.content_copy_outlined,
    UploadStage.forwarded => Icons.cloud_upload_outlined,
    UploadStage.stored || UploadStage.processed => Icons.check_circle_outline,
    UploadStage.processingFailed ||
    UploadStage.statusUnknown ||
    UploadStage.rejected ||
    UploadStage.failed => Icons.error_outline,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(uploadControllerProvider.notifier);
    final openable = _openableId;
    final colors = Theme.of(context).colorScheme;
    return AppCard(
      padded: false,
      child: AppListItem(
        leadingIcon: _icon,
        leadingIconColor: item.stage.isProblem ? colors.error : null,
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
