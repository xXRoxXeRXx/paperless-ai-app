import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/router.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_thumbnail.dart';
import '../data/document.dart';
import 'document_list_controller.dart';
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

/// One Document in the list: thumbnail, title, date, correspondent and
/// tags. Opens the Document on tap.
class DocumentRowTile extends ConsumerWidget {
  const DocumentRowTile({super.key, required this.row});

  final DocumentRow row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final metadata = ref.watch(documentMetadataProvider).value;
    final thumbnail = ref.watch(documentThumbnailProvider(row.id)).value;

    final correspondent = row.correspondentId == null
        ? null
        : metadata?.correspondentName(
            row.correspondentId!,
            libraryId: row.libraryId,
          );
    final tags = [
      for (final id in row.tagIds)
        ?metadata?.tagName(id, libraryId: row.libraryId),
    ];
    final firstLine = documentDateLine(context, row.created, correspondent);
    final lines = [
      if (firstLine.isNotEmpty) firstLine,
      if (tags.isNotEmpty) tags.join(', '),
    ];

    return AppListItem(
      leading: AppThumbnail(bytes: thumbnail),
      title: row.title,
      subtitle: lines.isEmpty ? null : lines.join('\n'),
      isThreeLine: lines.length > 1,
      below: row.snippet == null ? null : SnippetText(row.snippet!),
      onTap: () => context.push(AppRoutes.documentDetail(row.id)),
    );
  }
}
