part of '../fake_instance.dart';

/// One Saved View of a [FakeInstance]: [owner] is the username it belongs
/// to; with a [libraryId] it is shared with that Library.
class FakeSavedView {
  const FakeSavedView({
    required this.id,
    required this.name,
    this.filter = const {},
    this.inNavigation = false,
    this.libraryId,
    this.owner = 'anna',
  });

  final int id;
  final String name;

  /// The parameters of `GET /api/documents` the view stands for, `sort`
  /// included, as the Instance stores them.
  final Map<String, Object?> filter;
  final bool inNavigation;
  final int? libraryId;
  final String owner;
}

/// `GET /api/saved-views`.
mixin _SavedViews on _FakeInstanceBase {
  /// Every Saved View on the Instance, whoever it belongs to.
  List<FakeSavedView> savedViews = const [];

  /// The user's own views and those shared with a Library the key may
  /// read; none for a key without a user (the global key).
  ResponseBody _listSavedViews(RequestOptions options) {
    final account = keys[_presentedKey(options)];
    if (account == null || account.legacy) return _json(200, const []);
    bool readable(int libraryId) =>
        libraries.any((l) => l.id == libraryId) &&
        (account.libraryIds?.contains(libraryId) ?? true);
    return _json(200, [
      for (final view in savedViews)
        if (view.owner == account.username ||
            (view.libraryId != null && readable(view.libraryId!)))
          {
            'id': view.id,
            'name': view.name,
            'libraryId': view.libraryId,
            'filter': view.filter,
            'columns': const <String>[],
            'inNavigation': view.inNavigation,
            'shared': view.libraryId != null,
            'own': view.owner == account.username,
          },
    ]);
  }
}

final _savedViewRoutes = [
  _Route('GET', r'/api/saved-views', 'read', (fake, options, _) {
    return fake._listSavedViews(options);
  }),
];
