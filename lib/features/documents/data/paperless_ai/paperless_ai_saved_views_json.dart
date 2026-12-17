import '../saved_view.dart';
import 'paperless_ai_documents_json.dart';

// How the Paperless-AI API writes Saved Views (`GET /api/saved-views`)
// and how the app sends one (`POST /api/saved-views`).

/// The query parameters the client adds itself for paging; a view's filter
/// never sets them.
const _pagingParameters = {'cursor', 'limit'};

/// One entry of `GET /api/saved-views`; null when [json] has no id or name.
///
/// Its `filter` holds the parameters of `GET /api/documents`, `sort`
/// included, each as text; they are kept as they are, whether the app has
/// a filter of its own for them or not. A filter with a value that is no
/// text, number or yes/no cannot be sent as it is stored, so the view is
/// listed without a [SavedView.query].
SavedView? parsePaperlessAiSavedView(Object? json) {
  if (json is! Map) return null;
  final id = json['id'];
  final name = json['name'];
  if (id is! int || name is! String || name.trim().isEmpty) return null;
  return SavedView(
    id: id,
    name: name.trim(),
    query: switch (_parameters(json['filter'])) {
      final parameters? => SavedViewQuery(parameters),
      null => null,
    },
    pinned: json['inNavigation'] == true,
    shared: json['shared'] == true,
    canChange: json['own'] == true,
  );
}

/// The body of `POST /api/saved-views` for [draft]: its `filter` is what
/// the Document list sends for the query, `sort` included, so the view
/// shows the list the user saved.
Map<String, Object?> paperlessAiSavedViewJson(SavedViewDraft draft) => {
  'name': draft.name.trim(),
  'filter': paperlessAiDocumentQueryParameters(draft.query),
  'inNavigation': draft.pinned,
  'libraryId': draft.libraryId,
};

Map<String, String>? _parameters(Object? filter) {
  if (filter == null) return const {};
  if (filter is! Map) return null;
  final parameters = <String, String>{};
  for (final MapEntry(:key, :value) in filter.entries) {
    if (key is! String || _pagingParameters.contains(key)) continue;
    switch (value) {
      case null:
        continue;
      case String() || num() || bool():
        parameters[key] = '$value';
      default:
        return null;
    }
  }
  return parameters;
}
