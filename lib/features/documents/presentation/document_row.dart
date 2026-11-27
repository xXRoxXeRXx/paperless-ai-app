import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_pill.dart';
import '../../../core/widgets/app_thumbnail.dart';
import '../data/document.dart';
import 'document_list_controller.dart';
import 'document_selection.dart';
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

/// A Document's correspondent and tags as pills: the correspondent
/// neutral with a person icon, each tag tinted in the accent with a dot
/// in its own colour.
class DocumentMetadataPills extends StatelessWidget {
  const DocumentMetadataPills({
    super.key,
    this.correspondent,
    this.tags = const [],
  });

  final String? correspondent;

  /// Each tag's name and, when known, its colour.
  final List<(String, Color?)> tags;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: AppSpacingTokens.xs,
    runSpacing: AppSpacingTokens.xs,
    children: [
      if (correspondent != null)
        AppPill(label: correspondent!, icon: Icons.person_outline),
      for (final (name, color) in tags)
        AppPill(label: name, tone: AppPillTone.accent, dotColor: color),
    ],
  );
}

/// What sits below a Document row's title: the correspondent and tag
/// pills, then the search snippet; null when there is neither.
Widget? documentRowBelow({
  String? correspondent,
  List<(String, Color?)> tags = const [],
  String? snippet,
}) {
  final hasPills = correspondent != null || tags.isNotEmpty;
  final hasSnippet = snippet != null && snippet.isNotEmpty;
  if (!hasPills && !hasSnippet) return null;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      if (hasPills)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacingTokens.xs),
          child: DocumentMetadataPills(
            correspondent: correspondent,
            tags: tags,
          ),
        ),
      if (hasSnippet) SnippetText(snippet),
    ],
  );
}

/// One Document in the list: thumbnail, title, date, correspondent and
/// tags. Opens the Document on tap, beside or in place of the list.
class DocumentRowTile extends ConsumerWidget {
  const DocumentRowTile({super.key, required this.row});

  final DocumentRow row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final metadata = ref.watch(documentMetadataProvider).value;
    final thumbnail = ref.watch(documentThumbnailProvider(row.id)).value;
    final open = ref.watch(documentIsOpen(row.id));

    final correspondent = row.correspondentId == null
        ? null
        : metadata?.correspondentName(
            row.correspondentId!,
            libraryId: row.libraryId,
          );
    final tags = [
      for (final id in row.tagIds) ?metadata?.tag(id, libraryId: row.libraryId),
    ];
    final date = documentDateLine(context, row.created, null);

    return AppListItem(
      leading: AppThumbnail(bytes: thumbnail),
      title: row.title,
      subtitle: date.isEmpty ? null : date,
      below: documentRowBelow(
        correspondent: correspondent,
        tags: [for (final tag in tags) (tag.name, tag.color)],
        snippet: row.snippet,
      ),
      selected: open,
      onTap: () => ref.read(documentSelectionProvider.notifier).open(row.id),
    );
  }
}
