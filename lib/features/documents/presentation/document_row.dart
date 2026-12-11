import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/clock/now.dart';
import '../../../core/connection/connection_value.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_selection_check_avatar.dart';
import '../../../core/widgets/snippet_text.dart';
import '../data/document.dart';
import 'document_list_controller.dart';
import 'document_multiselect.dart';
import 'document_selection.dart';
import 'document_thumbnail.dart';

/// A Document's created date in short form for a list row: day and month
/// in the current year, such as `Oct 3`, with the year otherwise.
String documentShortDate(BuildContext context, DateTime created, DateTime now) {
  final locale = Localizations.localeOf(context).toLanguageTag();
  final format = created.year == now.year
      ? DateFormat.MMMd(locale)
      : DateFormat.yMMMd(locale);
  return format.format(created);
}

/// Resolved selection state and tap/long-press handlers for a Document tile
/// in either list or grid view.
class DocumentTileInteraction {
  const DocumentTileInteraction({
    required this.selected,
    required this.enabled,
    required this.isMultiSelected,
    required this.onTap,
    required this.onLongPress,
  });

  final bool selected;
  final bool enabled;
  final bool isMultiSelected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Resolves open/multiselect state and handlers for Document [id] in one
  /// place so list rows and grid cards share the same branching.
  static DocumentTileInteraction watch(
    WidgetRef ref, {
    required int id,
    bool selectionMode = false,
    bool canSelect = false,
    VoidCallback? onTap,
  }) {
    final open = ref.watch(documentIsOpen(id));
    final isMultiSelected = selectionMode
        ? ref.watch(documentIsMultiSelected(id))
        : false;
    return DocumentTileInteraction(
      selected: selectionMode ? isMultiSelected : open,
      enabled: !selectionMode || canSelect,
      isMultiSelected: isMultiSelected,
      onTap: selectionMode
          ? (canSelect
                ? () =>
                      ref.read(documentMultiselectProvider.notifier).toggle(id)
                : null)
          : (onTap ??
                () => ref.read(documentSelectionProvider.notifier).open(id)),
      onLongPress: !selectionMode && canSelect
          ? () => ref.read(documentMultiselectProvider.notifier).start(id)
          : null,
    );
  }
}

/// One Document in a list, as a Material 3 three-line item: its
/// thumbnail, the correspondent above the title, the created date at the
/// trailing edge and the tag names below. A search [snippet] takes the
/// place of the tags. Opens the Document on tap, beside or in place of
/// the list.
class DocumentListRow extends ConsumerWidget {
  const DocumentListRow({
    super.key,
    required this.id,
    required this.title,
    this.created,
    this.correspondent,
    this.tagNames = const [],
    this.snippet,
    this.onTap,
    this.selectionMode = false,
    this.canSelect = false,
  }) : _row = null;

  /// Builds a row directly from a [DocumentRow], resolving correspondent and
  /// tag names from [documentMetadataProvider].
  DocumentListRow.fromRow({
    super.key,
    required DocumentRow row,
    this.onTap,
    this.selectionMode = false,
    this.canSelect = false,
  }) : _row = row,
       id = row.id,
       title = row.title,
       created = row.created,
       correspondent = null,
       tagNames = const [],
       snippet = row.snippet;

  final DocumentRow? _row;
  final int id;
  final String title;
  final DateTime? created;
  final String? correspondent;
  final List<String> tagNames;
  final String? snippet;

  /// What a tap does; null opens the Document beside or in place of the
  /// Document list (unless [selectionMode] is active).
  final VoidCallback? onTap;
  final bool selectionMode;
  final bool canSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final interaction = DocumentTileInteraction.watch(
      ref,
      id: id,
      selectionMode: selectionMode,
      canSelect: canSelect,
      onTap: onTap,
    );
    final now = ref.watch(nowProvider)();
    final theme = Theme.of(context);

    String? resolvedCorrespondent = correspondent;
    List<String> resolvedTagNames = tagNames;
    var correspondentPending = false;
    var tagsPending = false;
    if (_row case final row?) {
      final namesPending = ref.watch(documentNamesPendingProvider);
      correspondentPending = namesPending && row.correspondentId != null;
      tagsPending = namesPending && row.tagIds.isNotEmpty;
      final metadata = ref.watch(documentMetadataProvider).currentValue;
      resolvedCorrespondent = row.correspondentId == null
          ? null
          : metadata?.correspondentName(
              row.correspondentId!,
              libraryId: row.libraryId,
            );
      resolvedTagNames = [
        for (final tagId in row.tagIds)
          ?metadata?.tagName(tagId, libraryId: row.libraryId),
      ];
    }

    final hasSnippet = snippet != null && snippet!.isNotEmpty;

    Widget leading;
    if (selectionMode && interaction.isMultiSelected) {
      leading = const AppSelectionCheckAvatar();
    } else {
      leading = DocumentThumbnail.listImage(id);
      if (selectionMode && !canSelect) {
        leading = Opacity(
          opacity: AppOpacityTokens.disabledContent,
          child: leading,
        );
      }
    }

    return AppListItem(
      leading: AppListLeading.widget(leading),
      overline: resolvedCorrespondent,
      overlinePending: correspondentPending,
      title: title,
      titleMaxLines: 1,
      trailing: created == null
          ? null
          : AppListTrailing.text(documentShortDate(context, created!, now)),
      subtitle: hasSnippet || resolvedTagNames.isEmpty
          ? null
          : resolvedTagNames.join(' · '),
      subtitlePending: tagsPending && !hasSnippet,
      subtitleMaxLines: 2,
      below: hasSnippet
          ? SnippetText(
              snippet!,
              maxLines: 2,
              textStyle: theme.textTheme.bodyMedium,
            )
          : null,
      isThreeLine: true,
      enabled: interaction.enabled,
      selected: interaction.selected,
      onTap: interaction.onTap,
      onLongPress: interaction.onLongPress,
    );
  }
}
