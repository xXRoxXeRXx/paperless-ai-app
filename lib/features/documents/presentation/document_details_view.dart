import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/router.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/connection/connection_value.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/links/link_opener.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_selectable_area.dart';
import '../../../core/widgets/app_sheet_layout.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../core/widgets/app_tag_chip.dart';
import '../../../core/widgets/app_tonal_icon.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/document.dart';
import '../data/document_detail.dart';
import '../data/document_metadata.dart';
import 'custom_field_format.dart';
import 'document_detail_controller.dart';
import 'document_filters.dart';
import 'document_list_controller.dart';
import 'document_selection.dart';
import 'storage_path_options.dart';

/// The content of the Details sheet: the read-only metadata of one
/// Document as Material 3 segmented groups: what the Document is (title,
/// id, classification, tags as chips in their own colours, Library),
/// its Custom Fields when it has any, when it came in, and its Processing
/// Status. Each row names the field
/// with the value below; a missing value shows a dash. The actions live
/// in the app bar, not here.
class DocumentDetailsView extends ConsumerWidget {
  const DocumentDetailsView({super.key, required this.documentId, this.scroll});

  final int documentId;

  /// The sheet's scroll controller, so dragging the rows also drags the
  /// sheet.
  final ScrollController? scroll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final detail = ref.watch(documentDetailProvider(documentId));
    final loaded = detail.value;
    if (loaded == null) {
      if (detail.hasError) {
        return AppStateView.error(
          title: l10n.detailLoadFailed,
          message: errorText(l10n, detail.error),
          actionLabel: l10n.tryAgain,
          onAction: () => ref.invalidate(documentDetailProvider(documentId)),
        );
      }
      return const AppStateView.loading();
    }

    final metadata = ref.watch(documentMetadataProvider).currentValue;
    // Empty in Companion Mode and without Libraries: no Library row then.
    final libraryNames = ref.watch(libraryNamesProvider);
    final locale = Localizations.localeOf(context).toLanguageTag();
    String? day(DateTime? date) =>
        date == null ? null : DateFormat.yMMMd(locale).format(date);
    final library = loaded.libraryId;
    final correspondent = loaded.correspondentId == null
        ? null
        : metadata?.correspondentName(
            loaded.correspondentId!,
            libraryId: library,
          );
    final type = loaded.documentTypeId == null
        ? null
        : metadata?.documentTypeName(
            loaded.documentTypeId!,
            libraryId: library,
          );
    // Hidden where the Instance or the Document's Library has none.
    final showStoragePath = storagePathOptions(
      ref.watch(capabilitiesProvider).current,
      metadata,
      libraryId: library,
    ).isNotEmpty;
    final storagePath = loaded.storagePathId == null
        ? null
        : metadata?.storagePathName(loaded.storagePathId!, libraryId: library);
    final tags = [
      for (final id in loaded.tagIds) ?metadata?.tag(id, libraryId: library),
    ];
    // A tag shows the Documents with it: the sheet closes, the list
    // filters by the tag (in this Document's Library) and opens.
    void showTagged(int tagId) {
      final router = GoRouter.of(context);
      showDocumentsWithTag(
        ref,
        tagId,
        libraryId: libraryNames.isEmpty ? null : library,
      );
      ref.read(documentSelectionProvider.notifier).close();
      Navigator.of(context).pop();
      router.go(AppRoutes.documents);
    }

    final libraryName = library == null ? null : libraryNames[library];

    final status = loaded.status;

    return AppSheetLayout(
      title: l10n.detailDetails,
      scroll: scroll,
      children: [
        const SizedBox(height: AppSpacingTokens.md),
        ...appListSegments([
          _Field(
            icon: Icons.title,
            label: l10n.detailTitle,
            value: loaded.title,
          ),
          _Field(
            icon: Icons.tag,
            label: l10n.detailDocumentId,
            value: '#$documentId',
          ),
          _Field(
            icon: Icons.person_outline,
            label: l10n.detailCorrespondent,
            value: correspondent,
          ),
          _Field(
            icon: Icons.category_outlined,
            label: l10n.detailDocumentType,
            value: type,
          ),
          if (showStoragePath)
            _Field(
              icon: Icons.account_tree_outlined,
              label: l10n.detailStoragePath,
              value: storagePath,
            ),
          _Field(
            icon: Icons.label_outline,
            label: l10n.detailTags,
            value: null,
            below: tags.isEmpty
                ? null
                : Padding(
                    padding: const EdgeInsets.only(top: AppSpacingTokens.xs),
                    child: Wrap(
                      spacing: AppSpacingTokens.sm,
                      runSpacing: AppSpacingTokens.sm,
                      children: [
                        for (final tag in tags)
                          AppTagChip(
                            label: tag.name,
                            color: tag.color,
                            tooltip: l10n.detailShowTaggedDocuments,
                            onPressed: () => showTagged(tag.id),
                          ),
                      ],
                    ),
                  ),
          ),
          if (libraryNames.isNotEmpty)
            _Field(
              icon: Icons.collections_bookmark_outlined,
              label: l10n.detailLibrary,
              value: libraryName,
            ),
        ]),
        if (loaded.customFields.isNotEmpty) ...[
          const SizedBox(height: AppSpacingTokens.lg),
          ...appListSegments([
            for (final value in loaded.customFields)
              _CustomField(
                value: value,
                definition: metadata?.customField(
                  value.fieldId,
                  libraryId: library,
                ),
              ),
          ]),
        ],
        const SizedBox(height: AppSpacingTokens.lg),
        ...appListSegments([
          _Field(
            icon: Icons.event_outlined,
            label: l10n.detailCreated,
            value: day(loaded.created),
          ),
          _Field(
            icon: Icons.add_circle_outline,
            label: l10n.detailAdded,
            value: day(loaded.added),
          ),
          _Field(
            icon: Icons.auto_stories_outlined,
            label: l10n.detailPages,
            value: loaded.pageCount?.toString(),
          ),
        ]),
        const SizedBox(height: AppSpacingTokens.lg),
        ...appListSegments([
          _Field(
            icon: switch (status) {
              ProcessingStatus.processed => Icons.check_circle_outline,
              ProcessingStatus.failed => Icons.error_outline,
              ProcessingStatus.skipped => Icons.do_not_disturb_on_outlined,
              null => Icons.hourglass_empty,
            },
            tone: status == ProcessingStatus.failed
                ? AppIconTone.error
                : AppIconTone.primary,
            label: l10n.detailProcessingStatus,
            value: switch (status) {
              ProcessingStatus.processed => l10n.detailStatusProcessed,
              ProcessingStatus.failed => l10n.detailStatusFailed,
              ProcessingStatus.skipped => l10n.detailStatusSkipped,
              null => l10n.detailStatusPending,
            },
          ),
        ]),
        const SizedBox(height: AppSpacingTokens.lg),
        ...appListSegments([_DocumentTextField(content: loaded.content)]),
      ],
    );
  }
}

/// One Custom Field of the Document: its name and its value formatted by
/// the field's type, selectable so it can be copied; a link has a button
/// that opens it in the browser. A value whose definition is unknown is
/// named by its field id.
class _CustomField extends ConsumerWidget {
  const _CustomField({required this.value, required this.definition});

  final DocumentCustomFieldValue value;
  final CustomFieldDefinition? definition;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final text = formatCustomFieldValue(
      definition,
      value.value,
      locale: Localizations.localeOf(context).toLanguageTag(),
      yes: l10n.detailCustomFieldYes,
      no: l10n.detailCustomFieldNo,
    );
    final link = definition?.dataType == 'url' && text != null
        ? Uri.tryParse(text)
        : null;
    final opensLink = link != null && link.hasScheme && link.host.isNotEmpty;
    final theme = Theme.of(context);
    return AppListItem(
      leading: AppListLeading.tonalIcon(
        _icon(definition?.dataType),
        tone: AppIconTone.primary,
      ),
      title: definition?.name ?? l10n.detailCustomFieldFallback(value.fieldId),
      subtitle: text == null ? '–' : null,
      below: text == null
          ? null
          : AppSelectableArea(
              child: Text(
                text,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
      trailing: opensLink
          ? AppListTrailing.widget(
              AppIconButton(
                tooltip: l10n.detailOpenLink,
                icon: Icons.open_in_new,
                onPressed: () => ref.read(linkOpenerProvider).open(link),
              ),
            )
          : null,
    );
  }

  static IconData _icon(String? dataType) => switch (dataType) {
    'string' => Icons.short_text,
    'longtext' => Icons.notes,
    'integer' || 'float' => Icons.numbers,
    'monetary' => Icons.payments_outlined,
    'boolean' => Icons.check_box_outlined,
    'date' => Icons.event_outlined,
    'url' => Icons.link,
    'select' => Icons.arrow_drop_down_circle_outlined,
    'documentlink' => Icons.description_outlined,
    _ => Icons.tune,
  };
}

/// The extracted document text row: shows a dash when empty, otherwise a
/// selectable preview capped at [_previewMaxLines] lines with a show
/// more/less toggle when longer and a copy button.
class _DocumentTextField extends StatefulWidget {
  const _DocumentTextField({required this.content});

  final String? content;

  @override
  State<_DocumentTextField> createState() => _DocumentTextFieldState();
}

class _DocumentTextFieldState extends State<_DocumentTextField> {
  static const _previewMaxLines = 5;

  bool _expanded = false;

  Future<void> _copy(String text) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: text));
    messenger.showSnackBar(SnackBar(content: Text(l10n.detailTextCopied)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final content = widget.content;
    if (content == null) {
      return _Field(
        icon: Icons.subject,
        label: l10n.detailDocumentText,
        value: null,
      );
    }

    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final direction = Directionality.of(context);
    final textScaler = MediaQuery.textScalerOf(context);

    return AppListItem(
      leading: const AppListLeading.tonalIcon(
        Icons.subject,
        tone: AppIconTone.primary,
      ),
      title: l10n.detailDocumentText,
      trailing: AppListTrailing.widget(
        AppIconButton(
          tooltip: l10n.detailCopyText,
          icon: Icons.copy_outlined,
          onPressed: () => _copy(content),
        ),
      ),
      below: Padding(
        padding: const EdgeInsets.only(top: AppSpacingTokens.xs),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final painter = TextPainter(
              text: TextSpan(text: content, style: style),
              maxLines: _previewMaxLines,
              textDirection: direction,
              textScaler: textScaler,
            )..layout(maxWidth: constraints.maxWidth);
            final overflows = painter.didExceedMaxLines;
            // It holds native paragraph memory, laid out on every build.
            painter.dispose();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppSelectableArea(
                  child: Text(
                    content,
                    maxLines: _expanded ? null : _previewMaxLines,
                    overflow: _expanded ? null : TextOverflow.ellipsis,
                    style: style,
                  ),
                ),
                if (overflows || _expanded) ...[
                  const SizedBox(height: AppSpacingTokens.xs),
                  AppButton(
                    label: _expanded
                        ? l10n.detailShowLess
                        : l10n.detailShowMore,
                    style: AppButtonStyle.text,
                    onPressed: () => setState(() => _expanded = !_expanded),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

/// One field of the details as a list row in a tonal icon: the [label]
/// as the row's title and the [value] below it, a dash when there is
/// none; [below] takes the value's place, such as the tag chips.
class _Field extends StatelessWidget {
  const _Field({
    required this.icon,
    required this.label,
    required this.value,
    this.tone = AppIconTone.primary,
    this.below,
  });

  final IconData icon;
  final String label;
  final String? value;
  final AppIconTone tone;
  final Widget? below;

  @override
  Widget build(BuildContext context) => AppListItem(
    leading: AppListLeading.tonalIcon(icon, tone: tone),
    title: label,
    subtitle: below == null ? (value ?? '–') : null,
    below: below,
  );
}
