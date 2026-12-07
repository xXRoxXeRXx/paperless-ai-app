part of '../fake_instance.dart';

/// One Library of a [FakeInstance] in the Built-in Archive. [role] is the
/// caller's role (`viewer`, `editor`, `owner`, or null for a non-member
/// administrator).
class FakeLibrary {
  const FakeLibrary({required this.id, required this.name, this.role});

  final int id;
  final String name;
  final String? role;
}

/// What every domain of a [FakeInstance] shares: the Instance's
/// configuration, its API Keys, and the Libraries that decide access.
abstract class _FakeInstanceBase {
  _FakeInstanceBase({
    required this.version,
    required this.archiveMode,
    required this.ragEnabled,
    required this.calendarEnabled,
    required this.setupRequired,
    required this.keys,
  });

  String version;
  FakeArchiveMode archiveMode;
  bool ragEnabled;

  /// `features.calendar`: the Instance looks for dates in Documents.
  bool calendarEnabled;
  bool setupRequired;
  final Map<String, FakeApiKey> keys;

  /// Whether the Built-in Archive reports Libraries at all.
  bool builtinHasLibraries = true;

  /// The Libraries `GET /api/libraries` lists (Built-in Archive only).
  List<FakeLibrary> libraries = const [
    FakeLibrary(id: 1, name: 'Household', role: 'editor'),
    FakeLibrary(id: 3, name: 'Family', role: 'viewer'),
  ];

  int? _libraryOf(FakeDocument d) =>
      archiveMode == FakeArchiveMode.builtin ? (d.libraryId ?? 1) : null;

  /// A 403 unless the key may change [document]: with Libraries, it needs
  /// the editor or owner role (or admin) in the Document's Library.
  ResponseBody? _denyUnlessWritable(
    RequestOptions options,
    FakeDocument document,
  ) {
    if (archiveMode != FakeArchiveMode.builtin || !builtinHasLibraries) {
      return null;
    }
    final libraryId = _libraryOf(document);
    final library = libraries.where((l) => l.id == libraryId).firstOrNull;
    final account = keys[_presentedKey(options)];
    final isAdmin = account == null || account.role == 'admin';
    final writable =
        library != null &&
        (library.role == 'editor' ||
            library.role == 'owner' ||
            (library.role == null && isAdmin));
    return writable ? null : _json(403, {'error': 'Forbidden'});
  }

  bool _canEditMetadataLibrary(RequestOptions options, int? libraryId) {
    if (archiveMode != FakeArchiveMode.builtin || !builtinHasLibraries) {
      return true;
    }
    if (libraryId == null) return true;
    final library = libraries.where((l) => l.id == libraryId).firstOrNull;
    if (library == null) return false;
    final account = keys[_presentedKey(options)];
    final isAdmin = account == null || account.role == 'admin';
    return library.role == 'editor' ||
        library.role == 'owner' ||
        (library.role == null && isAdmin);
  }
}

final _libraryRoutes = [
  _Route('GET', r'/api/libraries', 'read', (fake, options, _) {
    if (fake.archiveMode == FakeArchiveMode.paperless) {
      return _json(409, {
        'error': 'Libraries is not supported by this archive backend',
        'code': 'not_supported_by_backend',
      });
    }
    final allowed = fake.keys[_presentedKey(options)]?.libraryIds;
    return _json(200, [
      for (final library in fake.libraries)
        if (allowed == null || allowed.contains(library.id))
          {
            'id': library.id,
            'name': library.name,
            'description': '',
            'role': library.role,
            'documents': 0,
            'settings': <String, Object?>{},
            'createdAt': 1767225600000,
          },
    ]);
  }),
];
