/// The caller's role in a Library.
enum LibraryRole {
  viewer,
  editor,
  owner;

  static LibraryRole? tryParse(Object? value) => switch (value) {
    'viewer' => viewer,
    'editor' => editor,
    'owner' => owner,
    _ => null,
  };
}

/// A Library the API Key may read.
class Library {
  const Library({required this.id, required this.name, this.role});

  /// Parses one entry of `GET /api/libraries`; null when it is not one.
  static Library? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final name = json['name'];
    if (id is! int || name is! String) return null;
    return Library(
      id: id,
      name: name,
      role: LibraryRole.tryParse(json['role']),
    );
  }

  final int id;
  final String name;

  /// Null for an administrator who is not a member.
  final LibraryRole? role;
}
