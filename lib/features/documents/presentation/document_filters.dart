import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/capabilities/capabilities.dart';
import '../data/document_facets.dart';
import '../data/document_metadata.dart';
import '../data/document_query.dart';
import '../data/documents_repository.dart';
import 'document_list_controller.dart';

/// How the picked tags narrow the list.
enum TagMatch {
  /// Documents with at least one of them.
  any,

  /// Documents with every one of them.
  all,

  /// Documents with none of them.
  none,
}

/// Reading and changing the tag filter as one set of tags with a
/// [TagMatch], which is how the filter sheet shows it.
extension DocumentQueryTags on DocumentQuery {
  /// How the picked tags match; null when no tag is picked.
  TagMatch? get tagMatch => tagsAll.isNotEmpty
      ? TagMatch.all
      : tagsNone.isNotEmpty
      ? TagMatch.none
      : tagsAny.isNotEmpty
      ? TagMatch.any
      : null;

  /// The picked tags, whatever their [TagMatch].
  List<int> get pickedTags => [...tagsAny, ...tagsAll, ...tagsNone];

  /// The query with [tags] picked and matched by [match].
  DocumentQuery withTags(List<int> tags, TagMatch match) => copyWith(
    tagsAny: match == TagMatch.any ? tags : const [],
    tagsAll: match == TagMatch.all ? tags : const [],
    tagsNone: match == TagMatch.none ? tags : const [],
  );
}

/// The counts behind the filter options for the current query. Empty
/// while disconnected; an error just leaves the counts out.
final documentFacetsProvider = FutureProvider.autoDispose<DocumentFacets>((
  ref,
) async {
  final repository = ref.watch(documentsRepositoryProvider);
  // Sort does not change the counts.
  final query = ref.watch(
    documentQueryProvider.select(
      (q) => q.copyWith(sort: DocumentSort.newestCreated),
    ),
  );
  if (repository == null) return const DocumentFacets();
  return repository.fetchFacets(query);
}, retry: (_, _) => null);

/// The names of the readable Libraries by id, to tell filter options of
/// different Libraries apart. Empty without Libraries.
final libraryNamesProvider = Provider<Map<int, String>>((ref) {
  final caps = ref.watch(capabilitiesProvider).value;
  return {
    for (final library in caps?.libraries ?? const []) library.id: library.name,
  };
});

/// The filter options of one kind (tags, correspondents or document
/// types) for the chosen Library. Ids are only unique within a Library:
/// with every Library chosen, one id can stand for items of several, and
/// the Instance filters and counts them as one.
class FilterOptions {
  FilterOptions(this.items, {required this.libraryNames});

  /// Already limited to the chosen Library (see
  /// [DocumentMetadata.inLibrary]).
  final List<MetadataItem> items;
  final Map<int, String> libraryNames;

  /// How many items each id stands for.
  late final Map<int, int> _uses = () {
    final uses = <int, int>{};
    for (final item in items) {
      uses[item.id] = (uses[item.id] ?? 0) + 1;
    }
    return uses;
  }();

  /// True when [id] stands for items of more than one Library here.
  bool isShared(int id) => (_uses[id] ?? 0) > 1;

  /// The Library [item] belongs to, when several Libraries are shown.
  String? libraryOf(MetadataItem item) {
    final library = item.libraryId;
    if (library == null || libraryNames.length < 2) return null;
    return libraryNames[library];
  }

  /// [count] for [item], or null when it cannot be told apart from an
  /// item of another Library with the same id.
  int? countFor(MetadataItem item, int? count) =>
      isShared(item.id) ? null : count;

  /// A label for the picked [id]: the item's name, or every item it stands
  /// for with its Library; `#id` when the metadata does not know it.
  String label(int id) {
    final named = [
      for (final item in items)
        if (item.id == id) item,
    ];
    if (named.isEmpty) return '#$id';
    if (named.length == 1) return named.single.name;
    return [
      for (final item in named)
        switch (libraryOf(item)) {
          final library? => '${item.name} ($library)',
          null => item.name,
        },
    ].join(' / ');
  }
}

/// A range of days such as `May 1, 2026 – Sep 30, 2026`, in the app's
/// language; an open end shows as `…`.
String formatDayRange(BuildContext context, DateTime? from, DateTime? to) {
  final format = DateFormat.yMMMd(
    Localizations.localeOf(context).toLanguageTag(),
  );
  String day(DateTime? d) => d == null ? '…' : format.format(d);
  return '${day(from)} – ${day(to)}';
}
