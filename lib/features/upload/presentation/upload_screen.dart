import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/capabilities/capabilities_text.dart';
import '../../../core/clock/now.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/upload/document_picker.dart';
import '../../../core/widgets/app_bottom_actions.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_check_list_item.dart';
import '../../../core/widgets/app_choice_list_item.dart';
import '../../../core/widgets/app_date_range_picker.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_menu_button.dart';
import '../../../core/widgets/app_outlined_text_field.dart';
import '../../../core/widgets/app_section_heading.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_sheet_layout.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../core/widgets/app_tonal_icon.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../connection/presentation/capabilities_state_view.dart';
import '../../documents/data/document_metadata.dart';
import '../../documents/presentation/document_list_controller.dart';
import '../../scan/presentation/scan_capture.dart';
import 'upload_controller.dart';
import 'upload_item_row.dart';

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
          padding: const EdgeInsets.all(AppSpacingTokens.md),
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
  late final TextEditingController _title;

  UploadController get _controller =>
      ref.read(uploadControllerProvider.notifier);

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(
      text: ref.read(uploadControllerProvider).metadata.title ?? '',
    )..addListener(_onTitleChanged);
  }

  void _onTitleChanged() {
    final current = ref.read(uploadControllerProvider).metadata.title ?? '';
    if (_title.text != current) {
      _controller.setTitle(_title.text);
    }
  }

  @override
  void dispose() {
    _title
      ..removeListener(_onTitleChanged)
      ..dispose();
    super.dispose();
  }

  Future<void> _pickFiles() async {
    final files = await ref.read(documentPickerProvider).pick();
    if (mounted) _controller.addFiles(files);
  }

  Future<void> _pickDate(DateTime? initial) async {
    final picked = await showAppDatePicker(
      context,
      now: ref.read(nowProvider)(),
      initial: initial,
    );
    if (picked != null && mounted) {
      _controller.setCreated(picked);
    }
  }

  Future<void> _pickTags(List<MetadataItem> tags) => showAppBottomSheet(
    context,
    builder: (context, scroll) => Consumer(
      builder: (context, ref, _) {
        final chosen = ref.watch(
          uploadControllerProvider.select((form) => form.metadata.tagIds),
        );
        return AppSheetLayout(
          title: AppLocalizations.of(context).uploadTagsLabel,
          scroll: scroll,
          actions: [
            AppButton(
              label: AppLocalizations.of(context).filterDone,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
          children: appListSegments([
            for (final tag in tags)
              AppCheckListItem(
                title: tag.name,
                checked: chosen.contains(tag.id),
                onChanged: (_) => _controller.toggleTag(tag.id),
              ),
          ]),
        );
      },
    ),
  );

  void _done() {
    _controller.clearFinished();
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    ref.listen<String?>(
      uploadControllerProvider.select((form) => form.metadata.title),
      (_, next) {
        final text = next ?? '';
        if (_title.text != text) {
          _title.value = TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          );
        }
      },
    );
    final form = ref.watch(uploadControllerProvider);
    final showForm = form.draft.isNotEmpty || form.items.isEmpty;

    final list = ListView(
      padding: listPagePadding.copyWith(bottom: AppSpacingTokens.md),
      children: [
        if (form.items.isNotEmpty) ...[
          AppSectionHeading(l10n.uploadResultsHeading),
          AppSegmentedList(
            children: [
              for (final item in form.items) UploadItemRow(item: item),
            ],
          ),
        ],
        if (showForm) ...[
          AppSectionHeading(l10n.uploadFilesHeading),
          if (form.draft.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacingTokens.md,
                0,
                AppSpacingTokens.md,
                AppSpacingTokens.md,
              ),
              child: Text(
                l10n.uploadNoFiles,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          // The chosen files, then the ways to add more, in one group.
          AppSegmentedList(
            children: [
              for (final file in form.draft)
                AppListItem(
                  leading: AppListLeading.tonalIcon(
                    _fileIcon(file),
                    tone: AppIconTone.primary,
                  ),
                  title: file.name,
                  titleMaxLines: 1,
                  trailing: AppListTrailing.widget(
                    AppIconButton(
                      icon: Icons.close,
                      tooltip: l10n.uploadRemoveFile,
                      onPressed: () => _controller.removeFile(file),
                    ),
                  ),
                ),
              AppListItem(
                leading: const AppListLeading.tonalIcon(
                  Icons.attach_file,
                  tone: AppIconTone.primary,
                ),
                title: l10n.uploadChooseFiles,
                onTap: _pickFiles,
              ),
              AppListItem(
                leading: const AppListLeading.tonalIcon(
                  Icons.document_scanner_outlined,
                  tone: AppIconTone.primary,
                ),
                title: l10n.uploadScan,
                onTap: () => startScan(context, ref),
              ),
            ],
          ),
          if (form.draft.isNotEmpty) ..._details(l10n, form.metadata),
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
          onPressed: _controller.uploadAll,
        ),
      ];
    } else if (form.items.isNotEmpty) {
      actions = [
        AppButton(
          label: l10n.uploadMore,
          icon: Icons.attach_file,
          style: AppButtonStyle.tonal,
          onPressed: _pickFiles,
        ),
        AppButton(label: l10n.uploadDone, onPressed: _done),
      ];
    } else {
      actions = const [];
    }
    return Column(
      children: [
        Expanded(child: list),
        if (actions.isNotEmpty) AppBottomActions(children: actions),
      ],
    );
  }

  /// Title, then the date, Library, tags, correspondent and document type
  /// as rows showing their value. The metadata choices appear only when
  /// the key may read them.
  List<Widget> _details(AppLocalizations l10n, UploadMetadata draftMetadata) {
    final caps = widget.capabilities;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final availableMetadata = caps.canRead
        ? (ref.watch(documentMetadataProvider).value ?? DocumentMetadata.empty)
              .inLibrary(draftMetadata.libraryId)
        : DocumentMetadata.empty;
    final created = draftMetadata.created;
    final chosenTags = [
      for (final tag in availableMetadata.tags)
        if (draftMetadata.tagIds.contains(tag.id)) tag.name,
    ];
    return [
      AppSectionHeading(l10n.uploadDetailsHeading),
      AppOutlinedTextField(
        controller: _title,
        label: l10n.uploadTitleLabel,
        textInputAction: TextInputAction.done,
      ),
      const SizedBox(height: AppSpacingTokens.md),
      AppSegmentedList(
        children: [
          AppListItem(
            leading: const AppListLeading.tonalIcon(
              Icons.event_outlined,
              tone: AppIconTone.primary,
            ),
            title: l10n.uploadDateLabel,
            subtitle: created == null
                ? l10n.uploadNotSet
                : DateFormat.yMMMd(locale).format(created),
            trailing: created == null
                ? null
                : AppListTrailing.widget(
                    AppIconButton(
                      icon: Icons.close,
                      tooltip: l10n.uploadClearDate,
                      onPressed: () => _controller.setCreated(null),
                    ),
                  ),
            onTap: () => _pickDate(created),
          ),
          if (caps.hasLibraries && caps.uploadLibraries.isNotEmpty)
            _MetadataChoice(
              icon: Icons.folder_copy_outlined,
              label: l10n.uploadLibraryLabel,
              options: [
                AppMenuOption(value: null, label: l10n.uploadLibraryDefault),
                for (final library in caps.uploadLibraries)
                  AppMenuOption(value: library.id, label: library.name),
              ],
              selected: draftMetadata.libraryId,
              onSelected: _controller.selectLibrary,
            ),
          if (availableMetadata.tags.isNotEmpty)
            AppListItem(
              leading: const AppListLeading.tonalIcon(
                Icons.sell_outlined,
                tone: AppIconTone.primary,
              ),
              title: l10n.uploadTagsLabel,
              subtitle: chosenTags.isEmpty
                  ? l10n.uploadNotSet
                  : chosenTags.join(', '),
              trailing: const AppListTrailing.icon(Icons.chevron_right),
              onTap: () => _pickTags(availableMetadata.tags),
            ),
          if (availableMetadata.correspondents.isNotEmpty)
            _MetadataChoice.orNone(
              l10n,
              icon: Icons.person_outline,
              label: l10n.uploadCorrespondentLabel,
              items: availableMetadata.correspondents,
              selected: draftMetadata.correspondentId,
              onSelected: _controller.setCorrespondent,
            ),
          if (availableMetadata.documentTypes.isNotEmpty)
            _MetadataChoice.orNone(
              l10n,
              icon: Icons.category_outlined,
              label: l10n.uploadDocumentTypeLabel,
              items: availableMetadata.documentTypes,
              selected: draftMetadata.documentTypeId,
              onSelected: _controller.setDocumentType,
            ),
        ],
      ),
    ];
  }
}

IconData _fileIcon(UploadFile file) =>
    file.isPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined;

/// A detail row showing the [selected] option, with a menu to pick
/// another of [options], such as the Library or the correspondent.
class _MetadataChoice extends StatelessWidget {
  const _MetadataChoice({
    required this.icon,
    required this.label,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  /// A single choice of [items], or none.
  _MetadataChoice.orNone(
    AppLocalizations l10n, {
    required this.icon,
    required this.label,
    required List<MetadataItem> items,
    required this.selected,
    required this.onSelected,
  }) : options = [
         AppMenuOption(value: null, label: l10n.uploadNone),
         for (final item in items)
           AppMenuOption(value: item.id, label: item.name),
       ];

  final IconData icon;
  final String label;
  final List<AppMenuOption<int?>> options;
  final int? selected;
  final ValueChanged<int?> onSelected;

  @override
  Widget build(BuildContext context) {
    // The row picks by index, because its menu treats a null value as
    // "closed without choosing", and null ("none", "default") is a valid
    // option here.
    final index = options.indexWhere((o) => o.value == selected);
    return AppChoiceListItem<int>(
      leadingIcon: icon,
      leadingIconTone: AppIconTone.primary,
      title: label,
      tooltip: label,
      choices: [for (var i = 0; i < options.length; i++) i],
      label: (i) => options[i].label,
      value: index < 0 ? 0 : index,
      onSelected: (i) => onSelected(options[i].value),
    );
  }
}
