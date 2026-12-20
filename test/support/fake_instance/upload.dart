part of '../fake_instance.dart';

/// What `POST /api/documents/upload` of a Built-in [FakeInstance] does with
/// one file. Companion Mode always forwards.
enum FakeUploadOutcome { stored, duplicate, rejected, failed }

/// Why a Built-in [FakeInstance] refuses the Library an upload names.
enum _LibraryRefusal { notFound, forbidden }

/// One upload a [FakeInstance] received: the file and the form fields.
class FakeUpload {
  const FakeUpload({
    required this.fileName,
    required this.contentType,
    required this.length,
    required this.fields,
    required this.idempotencyKey,
  });

  final String fileName;
  final String? contentType;
  final int length;

  /// The form fields besides the file; repeated fields keep every value.
  final Map<String, List<String>> fields;
  final String? idempotencyKey;
}

/// `POST /api/documents/upload`: storing (Built-in) or forwarding
/// (Companion Mode) files, with `Idempotency-Key` replays.
mixin _Upload on _FakeInstanceBase, _Metadata, _Documents {
  /// What `POST /api/documents/upload` does with a file of the Built-in
  /// Archive, by file name. Stored files become new [documents].
  FakeUploadOutcome Function(String fileName) uploadOutcome = (_) =>
      FakeUploadOutcome.stored;

  /// The Processing Status a newly stored Document starts with; null is
  /// pending. Move it on with [setStatus].
  String? uploadedStatus;

  /// When set, `POST /api/documents/upload` answers only once it completes,
  /// after the file has been received (so the app saw its progress).
  Completer<void>? uploadGate;

  /// When true, the next upload is stored (or forwarded) but the answer is
  /// lost on the way back, like a connection that drops. Resets itself.
  bool loseNextUploadAnswer = false;

  /// When set, every upload fails this way before anything is stored.
  FakeUploadFailure? failUploads;

  /// Every upload the Instance received, in order (retries included).
  final List<FakeUpload> uploads = [];

  /// The Documents `POST /api/documents/lookup` finds, by the SHA-256 of
  /// their original file (lower case).
  final Map<String, int> filesHeld = {};

  /// Whether Companion Mode is in front of Paperless-ngx 2.x, which keeps
  /// MD5 checksums only: the lookup then answers 409
  /// `not_supported_by_backend`.
  bool companionInFrontOfNgx2 = false;

  /// The checksums of each `POST /api/documents/lookup`, in order.
  final List<List<String>> lookups = [];

  /// `POST /api/documents/lookup` (4.9.1+): each checksum with the
  /// Document holding it, or null; at most 1,000.
  ResponseBody _lookup(Object? body) {
    if (!isVersionAtLeast(version, fileLookupMinimumVersion)) {
      return _json(404, {'error': 'Not found'});
    }
    final wanted = body is Map ? body['sha256'] : null;
    if (wanted is! List || wanted.isEmpty || wanted.length > 1000) {
      return _json(400, {'error': 'sha256: 1 to 1000 checksums'});
    }
    final hashes = [for (final h in wanted) '$h'.toLowerCase()];
    lookups.add(hashes);
    if (companionInFrontOfNgx2) {
      return _json(409, {
        'error': 'Paperless-ngx 3.0 or newer is needed',
        'code': 'not_supported_by_backend',
      });
    }
    return _json(200, {for (final h in hashes) h: filesHeld[h]});
  }

  /// The first result given per `Idempotency-Key` and file: a repeat is
  /// answered from it instead of storing the file again.
  final Map<String, Map<String, Object?>> _idempotentResults = {};
  int _nextDocumentId = 1000;
  int _nextTaskId = 1;

  /// `POST /api/documents/upload`: one result per file, in order. A
  /// repeated `Idempotency-Key` stores nothing: a file stored before is
  /// answered as `duplicate` of that Document, any other result again.
  Future<ResponseBody> _upload(RequestOptions options, FormData form) async {
    if (failUploads case final failure?) return failure.answer(options);
    final fields = <String, List<String>>{};
    for (final f in form.fields) {
      (fields[f.key] ??= []).add(f.value);
    }
    final key = options.headers.entries
        .where((e) => e.key.toLowerCase() == 'idempotency-key')
        .map((e) => e.value?.toString())
        .firstOrNull;
    // A Library named by `libraryId` that is gone refuses each file; one
    // the caller may not add to refuses the whole request, as Paperless-AI
    // does. Neither is kept for a replay: the Instance tries a refused
    // file again.
    final libraryRefusal = _libraryRefusal(options, fields);
    final results = <Map<String, Object?>>[];
    for (final entry in form.files) {
      final file = entry.value;
      final name = file.filename ?? 'upload';
      uploads.add(
        FakeUpload(
          fileName: name,
          contentType: file.contentType?.mimeType,
          length: file.length,
          fields: fields,
          idempotencyKey: key,
        ),
      );
      if (libraryRefusal == _LibraryRefusal.forbidden) continue;
      if (libraryRefusal == _LibraryRefusal.notFound) {
        results.add({
          'filename': name,
          'status': 'rejected',
          'reason': 'Library not found',
        });
        continue;
      }
      final replay = key == null ? null : _idempotentResults['$key/$name'];
      final result = switch (replay) {
        {'status': 'stored', 'documentId': final id} => {
          'filename': name,
          'status': 'duplicate',
          'documentId': id,
        },
        null => _store(name, file, fields),
        _ => replay,
      };
      if (key != null && replay == null && result['status'] != 'failed') {
        _idempotentResults['$key/$name'] = result;
      }
      results.add(result);
    }
    if (libraryRefusal == _LibraryRefusal.forbidden) {
      return _json(403, {'error': 'You cannot add documents to this library'});
    }
    if (uploadGate != null) await uploadGate!.future;
    if (loseNextUploadAnswer) {
      loseNextUploadAnswer = false;
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'Connection closed while receiving data',
        error: const SocketException('Connection reset by peer'),
      );
    }
    return _json(200, {'results': results});
  }

  /// Why the Built-in Archive refuses the `libraryId` in [fields]; null
  /// when none is named or the caller may add Documents to it.
  _LibraryRefusal? _libraryRefusal(
    RequestOptions options,
    Map<String, List<String>> fields,
  ) {
    final raw = fields['libraryId']?.firstOrNull;
    if (raw == null || archiveMode != FakeArchiveMode.builtin) return null;
    final id = int.tryParse(raw);
    final library = libraries.where((l) => l.id == id).firstOrNull;
    if (library == null) return _LibraryRefusal.notFound;
    final account = keys[_presentedKey(options)];
    final isAdmin = account == null || account.role == 'admin';
    final writable =
        library.role == 'editor' ||
        library.role == 'owner' ||
        (library.role == null && isAdmin);
    return writable ? null : _LibraryRefusal.forbidden;
  }

  Map<String, Object?> _store(
    String name,
    MultipartFile file,
    Map<String, List<String>> fields,
  ) {
    if (archiveMode == FakeArchiveMode.paperless) {
      return {
        'filename': name,
        'status': 'forwarded',
        'taskId': 'task-${_nextTaskId++}',
      };
    }
    switch (uploadOutcome(name)) {
      case FakeUploadOutcome.stored:
        final id = _nextDocumentId++;
        String? one(String field) => fields[field]?.firstOrNull;
        final libraryId = int.tryParse(one('libraryId') ?? '');
        // A tag named on upload that does not exist yet is made, as the
        // Instance does.
        // Tag names come comma-separated.
        final tagNames = [
          for (final raw in fields['tags'] ?? <String>[])
            for (final name in raw.split(','))
              if (name.trim().isNotEmpty) name.trim(),
        ];
        for (final name in tagNames) {
          if (tags.any((t) => t.name == name)) continue;
          final next = tags.fold(100, (max, t) => t.id > max ? t.id : max) + 1;
          tags = [...tags, FakeMetadataItem(next, name, libraryId: libraryId)];
        }
        int? findId(List<FakeMetadataItem> items, String? name) {
          if (name == null || name.isEmpty) return null;
          for (final item in items) {
            if (item.name == name &&
                (libraryId == null ||
                    item.libraryId == null ||
                    item.libraryId == libraryId)) {
              return item.id;
            }
          }
          return null;
        }

        documents = [
          ...documents,
          FakeDocument(
            id,
            title: one('title') ?? name.replaceFirst(RegExp(r'\.[^.]*$'), ''),
            created: one('created'),
            correspondent: findId(correspondents, one('correspondent')),
            documentType: findId(documentTypes, one('documentType')),
            tags: [for (final t in tagNames) ?findId(tags, t)],
            mimeType: file.contentType?.mimeType ?? 'application/pdf',
            status: uploadedStatus,
            libraryId: libraryId,
            originalFileName: name,
          ),
        ];
        return {'filename': name, 'status': 'stored', 'documentId': id};
      case FakeUploadOutcome.duplicate:
        return {
          'filename': name,
          'status': 'duplicate',
          'documentId': documents.first.id,
        };
      case FakeUploadOutcome.rejected:
        return {
          'filename': name,
          'status': 'rejected',
          'error': 'Unsupported file type',
        };
      case FakeUploadOutcome.failed:
        return {
          'filename': name,
          'status': 'failed',
          'error': 'Could not store the file',
        };
    }
  }
}

final _uploadRoutes = [
  _Route(
    'POST',
    r'/api/documents/lookup',
    'read',
    (fake, options, _) => fake._lookup(options.data),
  ),
  _Route('POST', r'/api/documents/upload', 'upload', (fake, options, _) {
    final form = options.data;
    if (form is! FormData || form.files.isEmpty) {
      return _json(400, {'error': 'Send the files as multipart/form-data'});
    }
    return fake._upload(options, form);
  }),
];
