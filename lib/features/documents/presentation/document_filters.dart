import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/connection/connection_value.dart';
import '../data/document_facets.dart';
import '../data/document_metadata.dart';
import '../data/document_query.dart';
import '../data/documents_repository.dart';
import 'document_list_controller.dart';
import 'storage_path_options.dart';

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
  final caps = ref.watch(capabilitiesProvider).current;
  return {
    for (final library in caps?.libraries ?? const []) library.id: library.name,
  };
});

/// The tag, correspondent, document type and storage path options for
/// the chosen Library, shared by the filter sheet and the chips. No
/// storage paths where the Instance has none.
typedef DocumentFilterOptions = ({
  FilterOptions tags,
  FilterOptions correspondents,
  FilterOptions documentTypes,
  FilterOptions storagePaths,
});

final documentFilterOptionsProvider = Provider<DocumentFilterOptions>((ref) {
  final libraryId = ref.watch(documentQueryProvider.select((q) => q.libraryId));
  final caps = ref.watch(capabilitiesProvider).current;
  final metadata =
      (ref.watch(documentMetadataProvider).currentValue ??
              DocumentMetadata.empty)
          .inLibrary(libraryId);
  final libraryNames = ref.watch(libraryNamesProvider);
  FilterOptions options(List<MetadataItem> items) =>
      FilterOptions(items, libraryNames: libraryNames);
  return (
    tags: options(metadata.tags),
    correspondents: options(metadata.correspondents),
    documentTypes: options(metadata.documentTypes),
    storagePaths: options(storagePathOptions(caps, metadata)),
  );
});

/// The filter options of one kind (tags, correspondents, document types
/// or storage paths) for the chosen Library. Ids are only unique within a Library:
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
