import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/clock/now.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_list_item.dart';
import '../data/document.dart';
import 'document_list_controller.dart';
import 'document_selection.dart';
import 'document_thumbnail.dart';
import 'snippet_text.dart';

/// A Document's created date (in the app's language) and correspondent,
/// such as `Oct 3, 2026 · ACME`; empty when neither is known.
String documentDateLine(
  BuildContext context,
  DateTime? created,
  String? correspondent,
) {
  final locale = Localizations.localeOf(context).toLanguageTag();
  return [
    if (created != null) DateFormat.yMMMd(locale).format(created),
    ?correspondent,
  ].join(' · ');
}

/// A Document's created date in short form for a list row: day and month
/// in the current year, such as `Oct 3`, with the year otherwise.
String documentShortDate(BuildContext context, DateTime created, DateTime now) {
  final locale = Localizations.localeOf(context).toLanguageTag();
  final format = created.year == now.year
      ? DateFormat.MMMd(locale)
      : DateFormat.yMMMd(locale);
  return format.format(created);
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
    this.onLongPress,
    this.selectionMode = false,
    this.isMultiSelected = false,
    this.canSelect = true,
  });

  final int id;
  final String title;
  final DateTime? created;
  final String? correspondent;
  final List<String> tagNames;
  final String? snippet;

  /// What a tap does; null opens the Document beside or in place of the
  /// Document list (unless [selectionMode] is active).
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool selectionMode;
  final bool isMultiSelected;
  final bool canSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = ref.watch(documentIsOpen(id));
    final now = ref.watch(nowProvider)();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasSnippet = snippet != null && snippet!.isNotEmpty;
    final selected = selectionMode ? isMultiSelected : open;
    final enabled = !selectionMode || canSelect;

    Widget leading;
    if (selectionMode && isMultiSelected) {
      leading = SizedBox.square(
        dimension: AppListTokens.leadingImage,
        child: Center(
          child: CircleAvatar(
            radius: AppListTokens.leadingAvatar / 2,
            backgroundColor: colors.primary,
            foregroundColor: colors.onPrimary,
            child: const Icon(Icons.check),
          ),
        ),
      );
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
      overline: correspondent,
      title: title,
      titleMaxLines: 1,
      trailing: created == null
          ? null
          : AppListTrailing.text(documentShortDate(context, created!, now)),
      subtitle: hasSnippet || tagNames.isEmpty ? null : tagNames.join(' · '),
      subtitleMaxLines: 2,
      below: hasSnippet
          ? SnippetText(
              snippet!,
              maxLines: 2,
              textStyle: theme.textTheme.bodyMedium,
            )
          : null,
      isThreeLine: true,
      enabled: enabled,
      selected: selected,
      onTap: selectionMode
          ? (canSelect ? onTap : null)
          : (onTap ??
                () => ref.read(documentSelectionProvider.notifier).open(id)),
      onLongPress: onLongPress,
    );
  }
}

/// One row of the Document list, its names looked up in the metadata.
class DocumentRowTile extends ConsumerWidget {
  const DocumentRowTile({
    super.key,
    required this.row,
    this.onTap,
    this.onLongPress,
    this.selectionMode = false,
    this.isMultiSelected = false,
    this.canSelect = true,
  });

  final DocumentRow row;

  /// What a tap does; null opens the Document beside or in place of the
  /// Document list.
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool selectionMode;
  final bool isMultiSelected;
  final bool canSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final metadata = ref.watch(documentMetadataProvider).value;
    final correspondent = row.correspondentId == null
        ? null
        : metadata?.correspondentName(
            row.correspondentId!,
            libraryId: row.libraryId,
          );
    return DocumentListRow(
      id: row.id,
      title: row.title,
      created: row.created,
      correspondent: correspondent,
      tagNames: [
        for (final id in row.tagIds)
          ?metadata?.tagName(id, libraryId: row.libraryId),
      ],
      snippet: row.snippet,
      onTap: onTap,
      onLongPress: onLongPress,
      selectionMode: selectionMode,
      isMultiSelected: isMultiSelected,
      canSelect: canSelect,
    );
  }
}
