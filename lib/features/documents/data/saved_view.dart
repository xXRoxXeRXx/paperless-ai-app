import 'package:flutter/foundation.dart';

/// What a Saved View asks the Instance's Document list for, its sort order
/// included, without paging: on Paperless-AI its filter as stored, on
/// Paperless-ngx its filter rules translated. Only the repository of the
/// Instance reads [parameters]; the rest of the app passes it on.
@immutable
class SavedViewQuery {
  const SavedViewQuery(this.parameters);

  /// The query parameters of the Instance's Document list.
  final Map<String, String> parameters;

  @override
  bool operator ==(Object other) =>
      other is SavedViewQuery && mapEquals(other.parameters, parameters);

  @override
  int get hashCode => Object.hashAll([
    for (final MapEntry(:key, :value) in parameters.entries)
      Object.hash(key, value),
  ]);
}

/// A Saved View: a named filter and sort order for the Document list,
/// stored on the Instance for a user (on Paperless-AI optionally shared
/// with a Library), and opened in the app as a filtered Document list.
@immutable
class SavedView {
  const SavedView({
    required this.id,
    required this.name,
    required this.query,
    this.pinned = false,
    this.shared = false,
  });

  final int id;
  final String name;

  /// What the view asks the Document list for. Null when the view uses a
  /// filter the app cannot apply: it is listed but never opened, rather
  /// than opened with a filter left out.
  final SavedViewQuery? query;

  /// Put in the navigation (Paperless-AI) or the sidebar (Paperless-ngx)
  /// in the web interface: listed first.
  final bool pinned;

  /// Shared with a Library on Paperless-AI.
  final bool shared;

  /// Whether the app can open the view.
  bool get canOpen => query != null;

  @override
  bool operator ==(Object other) =>
      other is SavedView &&
      other.id == id &&
      other.name == name &&
      other.pinned == pinned &&
      other.shared == shared &&
      other.query == query;

  @override
  int get hashCode => Object.hash(id, name, pinned, shared, query);

  @override
  String toString() => 'SavedView($id, $name)';
}

/// [views] in the order the app lists them: pinned ones first, then the
/// rest, each by name.
List<SavedView> sortSavedViews(Iterable<SavedView> views) =>
    [...views]..sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return byName != 0 ? byName : a.id.compareTo(b.id);
    });
