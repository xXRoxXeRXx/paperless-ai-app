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
}

/// One note attached to a Document: in the Built-in Archive (Paperless-AI
/// 4.8.1+) or on Paperless-ngx, as `GET /api/documents/<id>/notes` lists it.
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
}
