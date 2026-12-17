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

  FakeSavedView copyWith({String? name}) => FakeSavedView(
    id: id,
    name: name ?? this.name,
    filter: filter,
    inNavigation: inNavigation,
    libraryId: libraryId,
    owner: owner,
  );
}

/// `GET`, `POST`, `PATCH` and `DELETE` on `/api/saved-views`.
mixin _SavedViews on _FakeInstanceBase {
  /// Every Saved View on the Instance, whoever it belongs to.
  List<FakeSavedView> savedViews = const [];

  /// The user's own views and those shared with a Library the key may
  /// read; none for a key without a user (the global key).
  ResponseBody _listSavedViews(RequestOptions options) {
    final account = keys[_presentedKey(options)];
    if (account == null || account.legacy) return _json(200, const []);
    return _json(200, [
      for (final view in savedViews)
        if (view.owner == account.username ||
            (view.libraryId != null &&
                _savedViewLibraryReadable(account, view.libraryId!)))
          _savedViewJson(view, account),
    ]);
  }

  bool _savedViewLibraryReadable(FakeApiKey account, int libraryId) =>
      libraries.any((l) => l.id == libraryId) &&
      (account.libraryIds?.contains(libraryId) ?? true);

  Map<String, Object?> _savedViewJson(FakeSavedView view, FakeApiKey account) =>
      {
        'id': view.id,
        'name': view.name,
        'libraryId': view.libraryId,
        'filter': view.filter,
        'columns': const <String>[],
        'inNavigation': view.inNavigation,
        'shared': view.libraryId != null,
        'own': view.owner == account.username,
      };

  /// `POST /api/saved-views`: a key without a user gets 400, a Library it
  /// may not read 404.
  ResponseBody _createSavedView(RequestOptions options) {
    final account = keys[_presentedKey(options)];
    if (account == null || account.legacy) {
      return _json(400, {'error': 'Only users have saved views'});
    }
    final body = options.data;
    if (body is! Map) return _json(400, {'error': 'Invalid body'});
    final name = body['name'];
    if (name is! String || name.trim().isEmpty || name.trim().length > 100) {
      return _json(400, {'error': 'body/name is invalid'});
    }
    final libraryId = body['libraryId'];
    if (libraryId is int && !_savedViewLibraryReadable(account, libraryId)) {
      return _json(404, {'error': 'Library not found'});
    }
    final view = FakeSavedView(
      id: savedViews.fold(100, (max, v) => v.id > max ? v.id : max) + 1,
      name: name.trim(),
      filter: {...?(body['filter'] as Map?)?.cast<String, Object?>()},
      inNavigation: body['inNavigation'] == true,
      libraryId: libraryId is int ? libraryId : null,
      owner: account.username,
    );
    savedViews = [...savedViews, view];
    return _json(200, _savedViewJson(view, account));
  }

  /// The user's own view [m] passed to [answer]; others' views are 404.
  ResponseBody _ownSavedView(
    RequestOptions options,
    RegExpMatch m,
    ResponseBody Function(FakeSavedView view, FakeApiKey account) answer,
  ) {
    final account = keys[_presentedKey(options)];
    final id = int.parse(m.group(1)!);
    final view = savedViews.where((v) => v.id == id).firstOrNull;
    if (account == null ||
        account.legacy ||
        view == null ||
        view.owner != account.username) {
      return _json(404, {'error': 'View not found'});
    }
    return answer(view, account);
  }
}

final _savedViewRoutes = [
  _Route('GET', r'/api/saved-views', 'read', (fake, options, _) {
    return fake._listSavedViews(options);
  }),
  _Route('POST', r'/api/saved-views', 'write', (fake, options, _) {
    return fake._createSavedView(options);
  }),
  _Route('PATCH', r'/api/saved-views/(\d+)', 'write', (fake, options, m) {
    return fake._ownSavedView(options, m, (view, account) {
      final body = options.data;
      final name = body is Map ? body['name'] : null;
      if (name is! String || name.trim().isEmpty) {
        return _json(400, {'error': 'body/name is invalid'});
      }
      final renamed = view.copyWith(name: name.trim());
      fake.savedViews = [
        for (final v in fake.savedViews) v.id == view.id ? renamed : v,
      ];
      return _json(200, fake._savedViewJson(renamed, account));
    });
  }),
  _Route('DELETE', r'/api/saved-views/(\d+)', 'write', (fake, options, m) {
    return fake._ownSavedView(options, m, (view, _) {
      fake.savedViews = [
        for (final v in fake.savedViews)
          if (v.id != view.id) v,
      ];
      return _json(200, {'ok': true});
    });
  }),
];
