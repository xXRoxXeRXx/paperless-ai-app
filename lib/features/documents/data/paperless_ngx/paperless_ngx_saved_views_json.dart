import '../document_query.dart';
import '../saved_view.dart';

// How the Paperless-ngx API writes Saved Views (`GET /api/saved_views/`),
// and how their filter rules translate into the query parameters of
// `GET /api/documents/`. Built from the API: the `rule_type` choices of a
// saved view's filter rules and the filters of the Document list.

/// How the rules of one type go into the query.
enum _Combine {
  /// One rule: its value is the parameter's value.
  single,

  /// One rule: its value is the id of a tag, correspondent, document type,
  /// storage path or Document.
  id,

  /// One rule per id: the ids, joined with commas, are the value.
  ids,
}

// The rule types the app writes; [_ruleParameters] reads each back as the
// parameter the Document list sends for the same filter.
const _fulltextQuery = 20;
const _hasTagsAll = 6;
const _hasCorrespondentIn = 26;
const _hasDocumentTypeIn = 28;
const _hasStoragePathIn = 30;
const _createdTo = 43;
const _createdFrom = 44;
const _addedTo = 45;
const _addedFrom = 46;

/// The parameter of `GET /api/documents/` a filter rule type stands for.
/// Types left out (owners, custom field presence, mime type, duplicates,
/// "has any tag", "does not have ASN") are not applied by the app yet: a
/// view using one is listed but not opened.
const _ruleParameters = <int, (String, _Combine)>{
  0: ('title__icontains', _Combine.single),
  1: ('content__icontains', _Combine.single),
  2: ('archive_serial_number', _Combine.single),
  3: ('correspondent__id', _Combine.id),
  4: ('document_type__id', _Combine.id),
  5: ('is_in_inbox', _Combine.single),
  _hasTagsAll: ('tags__id__all', _Combine.ids),
  8: ('created__lt', _Combine.single),
  9: ('created__gt', _Combine.single),
  10: ('created__year', _Combine.single),
  11: ('created__month', _Combine.single),
  12: ('created__day', _Combine.single),
  13: ('added__date__lt', _Combine.single),
  14: ('added__date__gt', _Combine.single),
  15: ('modified__date__lt', _Combine.single),
  16: ('modified__date__gt', _Combine.single),
  17: ('tags__id__none', _Combine.ids),
  19: ('title_content', _Combine.single),
  _fulltextQuery: ('query', _Combine.single),
  21: ('more_like_id', _Combine.id),
  22: ('tags__id__in', _Combine.ids),
  23: ('archive_serial_number__gt', _Combine.single),
  24: ('archive_serial_number__lt', _Combine.single),
  25: ('storage_path__id', _Combine.id),
  _hasCorrespondentIn: ('correspondent__id__in', _Combine.ids),
  27: ('correspondent__id__none', _Combine.ids),
  _hasDocumentTypeIn: ('document_type__id__in', _Combine.ids),
  29: ('document_type__id__none', _Combine.ids),
  _hasStoragePathIn: ('storage_path__id__in', _Combine.ids),
  31: ('storage_path__id__none', _Combine.ids),
  42: ('custom_field_query', _Combine.single),
  _createdTo: ('created__lte', _Combine.single),
  _createdFrom: ('created__gte', _Combine.single),
  _addedTo: ('added__date__lte', _Combine.single),
  _addedFrom: ('added__date__gte', _Combine.single),
  48: ('title_search', _Combine.single),
  49: ('text', _Combine.single),
};

/// One entry of `GET /api/saved_views/`; null when [json] has no id or
/// name.
///
/// It is pinned when the view itself says so (`show_in_sidebar`, API v9)
/// or, from API v10 on, when [sidebarViewIds] (the user's UI settings)
/// name it. Its rules become its [SavedView.query]
/// ([paperlessNgxSavedViewParameters]).
SavedView? parsePaperlessNgxSavedView(
  Object? json, {
  Set<int> sidebarViewIds = const {},
}) {
  if (json is! Map) return null;
  final id = json['id'];
  final name = json['name'];
  if (id is! int || name is! String || name.trim().isEmpty) return null;
  final sortField = json['sort_field'];
  return SavedView(
    id: id,
    name: name.trim(),
    query: switch (paperlessNgxSavedViewParameters(
      json['filter_rules'],
      sortField: sortField is String ? sortField : null,
      sortReverse: json['sort_reverse'] == true,
    )) {
      final parameters? => SavedViewQuery(parameters),
      null => null,
    },
    pinned: json['show_in_sidebar'] == true || sidebarViewIds.contains(id),
    // Paperless-ngx before object permissions said nothing: theirs to change.
    canChange: json['user_can_change'] != false,
  );
}

/// The body of `POST /api/saved_views/` for [draft]: the query's filters as
/// `filter_rules`, one rule per id, and its sort. Opened again, the view
/// asks for what the Document list asks for the query.
///
/// The view is put neither on the dashboard nor in the sidebar: API v9
/// needs both flags, later versions ignore them.
Map<String, Object?> paperlessNgxSavedViewJson(SavedViewDraft draft) {
  final query = draft.query;
  final text = query.text.trim();
  Map<String, Object?> rule(int type, String value) => {
    'rule_type': type,
    'value': value,
  };
  return {
    'name': draft.name.trim(),
    'show_on_dashboard': false,
    'show_in_sidebar': false,
    'sort_field': query.sort.field.name,
    'sort_reverse': query.sort.descending,
    'filter_rules': [
      if (text.isNotEmpty) rule(_fulltextQuery, text),
      for (final id in query.tags.ids) rule(_hasTagsAll, '$id'),
      for (final id in query.correspondentIds) rule(_hasCorrespondentIn, '$id'),
      for (final id in query.documentTypeIds) rule(_hasDocumentTypeIn, '$id'),
      for (final id in query.storagePathIds) rule(_hasStoragePathIn, '$id'),
      if (query.created.from case final from?)
        rule(_createdFrom, DayRange.format(from)),
      if (query.created.to case final to?)
        rule(_createdTo, DayRange.format(to)),
      if (query.added.from case final from?)
        rule(_addedFrom, DayRange.format(from)),
      if (query.added.to case final to?) rule(_addedTo, DayRange.format(to)),
    ],
  };
}

/// Whether the views of `GET /api/saved_views/` say themselves whether
/// they are in the sidebar: API v9 does, v10 keeps it in the UI settings.
bool paperlessNgxSavedViewsCarrySidebar(List<Object?> views) =>
    views.every((view) => view is Map && view.containsKey('show_in_sidebar'));

/// The ids of the views in the sidebar, from the `settings` of
/// `GET /api/ui_settings/` (API v10: `saved_views.sidebar_views_visible_ids`).
Set<int> parsePaperlessNgxSidebarViewIds(Object? uiSettings) {
  final settings = uiSettings is Map ? uiSettings['settings'] : null;
  final views = settings is Map ? settings['saved_views'] : null;
  final ids = views is Map ? views['sidebar_views_visible_ids'] : null;
  return {
    if (ids is List)
      for (final id in ids)
        if (id is int) id else if (id is String) ?int.tryParse(id),
  };
}

/// The query parameters of `GET /api/documents/` for a view's [rules]
/// (`filter_rules`) and its sort: `ordering` is [sortField], with a minus
/// when [sortReverse]. Null when a rule cannot be applied: a type the app
/// does not translate, a rule without a value, an id that is no number, or
/// a rule type that takes one value given more than once.
Map<String, String>? paperlessNgxSavedViewParameters(
  Object? rules, {
  String? sortField,
  bool sortReverse = false,
}) {
  if (rules is! List) return null;
  final values = <int, List<String>>{};
  for (final rule in rules) {
    if (rule is! Map) return null;
    final type = rule['rule_type'];
    final value = rule['value'];
    if (type is! int) return null;
    final mapping = _ruleParameters[type];
    if (mapping == null) return null;
    final (_, combine) = mapping;
    final text = switch (value) {
      String() => value.trim(),
      int() => '$value',
      _ => null,
    };
    if (text == null || text.isEmpty) return null;
    if (combine != _Combine.single && int.tryParse(text) == null) {
      return null;
    }
    (values[type] ??= []).add(text);
  }
  final parameters = <String, String>{
    if (sortField case final field? when field.trim().isNotEmpty)
      'ordering': '${sortReverse ? '-' : ''}${field.trim()}',
  };
  for (final MapEntry(key: type, value: texts) in values.entries) {
    final (name, combine) = _ruleParameters[type]!;
    if (combine != _Combine.ids && texts.length > 1) return null;
    parameters[name] = texts.join(',');
  }
  return parameters;
}
