/// The user who wrote a [DocumentNote], when the Instance reports it.
class DocumentNoteUser {
  const DocumentNoteUser({
    required this.id,
    required this.username,
    this.displayName,
  });

  final int id;
  final String username;
  final String? displayName;

  /// Parses the nested `user` object; null when [json] lacks an id or username.
  static DocumentNoteUser? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final username = json['username'];
    if (id is! int || username is! String || username.isEmpty) return null;
    final displayName = json['displayName'];
    return DocumentNoteUser(
      id: id,
      username: username,
      displayName: displayName is String && displayName.isNotEmpty
          ? displayName
          : null,
    );
  }
}

/// One note attached to a Document in the Built-in Archive (Paperless-AI
/// 4.8.1+), as `GET /api/documents/<id>/notes` lists it.
class DocumentNote {
  const DocumentNote({
    required this.id,
    required this.text,
    required this.createdAt,
    this.author,
    this.user,
    this.canDelete = false,
  });

  /// Maximum character length accepted by `POST /api/documents/<id>/notes`.
  static const maxLength = 20000;

  final int id;
  final String text;
  final DateTime createdAt;

  /// The display name or username of the author; null when unknown.
  final String? author;

  /// The structured author record, when the Instance sent one.
  final DocumentNoteUser? user;

  /// Whether the Instance allows the current user to delete this note.
  final bool canDelete;

  /// Parses one note; null when [json] lacks an id, text or creation time.
  static DocumentNote? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final text = json['text'];
    final createdAt = _time(json['createdAt']);
    if (id is! int || text is! String || createdAt == null) return null;
    final user = DocumentNoteUser.tryParse(json['user']);
    final rawAuthor = json['author'];
    final author = rawAuthor is String && rawAuthor.isNotEmpty
        ? rawAuthor
        : user?.displayName ?? user?.username;
    return DocumentNote(
      id: id,
      text: text,
      createdAt: createdAt,
      author: author,
      user: user,
      canDelete: json['canDelete'] == true,
    );
  }

  /// An epoch-milliseconds timestamp as UTC; null when absent.
  static DateTime? _time(Object? value) => value is num
      ? DateTime.fromMillisecondsSinceEpoch(value.toInt(), isUtc: true)
      : null;
}
