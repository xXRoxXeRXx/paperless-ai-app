import 'package:crypto/crypto.dart';

import '../../../../core/instance/instance_error.dart';
import '../../../../core/instance/paperless_ngx_client.dart';
import '../upload_repository.dart';

/// [UploadRepository] of a Paperless-ngx Instance, through
/// [PaperlessNgxClient].
///
/// Paperless-ngx has no idempotent upload: `post_document` ignores an
/// `Idempotency-Key`, so none is sent. When the Instance took a file but
/// its answer was lost (a timeout, or a 504 from a proxy), posting it again
/// behaves per release:
///
/// - 2.x always refuses a duplicate (by MD5, trash included): the second
///   task fails as a duplicate and no second Document is created.
/// - 3.x consumes a duplicate by default and only logs a warning; it
///   refuses one only with `PAPERLESS_CONSUMER_DELETE_DUPLICATES=true`.
///   Posting again would create a second Document.
///
/// So a retry after a lost answer first looks for a Document with the
/// file's checksum (SHA-256 on 3.x, MD5 on 2.x) and, when there is one,
/// does not post again. The lookup misses a file whose first task is still
/// consuming it, and Documents the user may not view.
class PaperlessNgxUploadRepository implements UploadRepository {
  PaperlessNgxUploadRepository({required this._client});

  final PaperlessNgxClient _client;

  /// `POST /api/documents/post_document/` with one [file] (multipart field
  /// `document`). Paperless-ngx answers with the UUID of the task that
  /// consumes the file: [UploadForwarded] with that [TaskTarget], whose
  /// Processing Status [fetchProcessingUpdate] reads. A refused file (400,
  /// such as an unsupported type) is
  /// [UploadRejected] with the Instance's reason. [idempotencyKey] is not
  /// sent (see the class comment). [tags] are sent by id, one `tags` field
  /// each; a 400 that names `tags` means one is gone:
  /// [UploadTagNotFoundError]. Paperless-ngx has no Libraries: [libraryId]
  /// is ignored.
  ///
  /// [afterLostAnswer]: when the Instance already holds a Document with the
  /// file's checksum, nothing is posted and the result is [UploadDuplicate]
  /// of it.
  @override
  Future<UploadResult> upload(
    UploadFile file, {
    required String idempotencyKey,
    bool afterLostAnswer = false,
    List<UploadTag> tags = const [],
    int? libraryId,
    InstanceCancelToken? cancelToken,
    void Function(double sent)? onProgress,
  }) async {
    if (afterLostAnswer) {
      if (await _storedAs(file) case final documentId?) {
        return UploadDuplicate(documentId);
      }
    }
    final Object? json;
    try {
      json = await _client.postMultipart(
        '/api/documents/post_document/',
        fields: {
          'tags': [
            for (final tag in tags)
              if (tag.id case final id?) '$id',
          ],
        },
        files: [('document', file)],
        cancelToken: cancelToken,
        onSendProgress: onProgress == null
            ? null
            : (sent, total) => onProgress(total <= 0 ? 0 : sent / total),
      );
    } on BadRequestError catch (e) {
      if (e.statusCode != 400) rethrow;
      if (e.body case {'tags': _}) throw const UploadTagNotFoundError();
      return UploadRejected(e.message);
    }
    if (json is! String || json.trim().isEmpty) {
      throw const NotPaperlessAiError();
    }
    return UploadForwarded(target: TaskTarget(json.trim()));
  }

  /// The Document that holds [file], found by its checksum through
  /// `GET /api/documents/?checksum__iexact=<hex>`; null when there is none
  /// or the user may not list Documents. While the release is unknown both
  /// checksums are tried.
  Future<int?> _storedAs(UploadFile file) async {
    final major = _major;
    final hashes = [
      if (major == null || major >= 3) sha256,
      if (major == null || major < 3) md5,
    ];
    for (final hash in hashes) {
      final digest = await hash.bind(file.openRead()).first;
      try {
        if (await _withChecksum('$digest') case final id?) return id;
      } on ForbiddenError {
        return null;
      }
    }
    return null;
  }

  /// One `GET /api/documents/?checksum__iexact=<hex>` per file: by SHA-256
  /// on 3.x, by MD5 on 2.x, which keeps no SHA-256. The release comes with
  /// every answer, so a first file asked by SHA-256 while it is unknown is
  /// asked again by MD5 when the answer says 2.x. A user who may not list
  /// Documents gets nothing found.
  @override
  Future<Set<String>> filesHeld(List<FileChecksums> files) async {
    final held = <String>{};
    try {
      for (final file in files) {
        var asked = false;
        if (_major == null) {
          // The answer names the release.
          asked = true;
          if (await _withChecksum(file.sha256) != null) held.add(file.sha256);
        }
        // Without a release in the answers, 3.x is assumed.
        final keepsSha256 = (_major ?? 3) >= 3;
        if (keepsSha256 && asked) continue;
        final String checksum;
        try {
          checksum = keepsSha256 ? file.sha256 : await file.md5();
        } on Object {
          // Unreadable now: uploading it fails as well, and the next sync
          // asks again. The other files are still asked about.
          continue;
        }
        if (await _withChecksum(checksum) != null) held.add(file.sha256);
      }
    } on ForbiddenError {
      return held;
    }
    return held;
  }

  int? get _major =>
      int.tryParse(_client.instanceVersion?.split('.').first.trim() ?? '');

  /// The id of a Document whose original file has [checksum]; null when
  /// none has.
  Future<int?> _withChecksum(String checksum) async {
    final json = await _client.getJson(
      '/api/documents/',
      query: {'checksum__iexact': checksum, 'page_size': '1'},
      quiet: true,
    );
    return switch (json) {
      {'results': [{'id': final int id}, ...]} => id,
      _ => null,
    };
  }

  /// `GET /api/tasks/?task_id=<uuid>` of a [TaskTarget]: none or one task,
  /// as a plain list (API v9) or a page (v10). The task is not
  /// acknowledged, so the Paperless-ngx web app still lists it.
  /// Paperless-ngx keeps no Processing Status on a Document: a
  /// [DocumentTarget] is [NotFoundError].
  @override
  Future<ProcessingUpdate?> fetchProcessingUpdate(
    ProcessingTarget target,
  ) async {
    final taskId = switch (target) {
      TaskTarget(:final taskId) => taskId,
      DocumentTarget() => throw const NotFoundError(),
    };
    final json = await _client.getJson(
      '/api/tasks/',
      query: {'task_id': taskId},
    );
    final tasks = switch (json) {
      final List list => list,
      {'results': final List list} => list,
      _ => throw const NotPaperlessAiError(),
    };
    return tasks.isEmpty ? null : parsePaperlessNgxTask(tasks.first);
  }
}

/// How a Paperless-ngx task ended; null while `PENDING` or `STARTED` (or
/// any status the app does not know). A `FAILURE` for a duplicate is
/// [ProcessingStatus.skipped], with the Document that already holds the
/// file when the task names it.
///
/// API v9 writes the status in capitals and the Document as
/// `related_document` (a string on 2.x, a number on 3.x); v10 writes the
/// status in lower case and the Documents as `related_document_ids`.
///
/// v9 names a duplicate only in its `result` text ("It is a duplicate of
/// Bill (#7)"). v10 has no result text: it names the existing Document in
/// `result_data.duplicate_of` (verified at paperless-ngx 3.6.0).
ProcessingUpdate? parsePaperlessNgxTask(Object? json) {
  if (json is! Map) return null;
  final result = json['result'] ?? json['result_message'];
  final status = json['status'];
  final related = json['related_document_ids'];
  final relatedId = _documentId(
    related is List && related.isNotEmpty
        ? related.first
        : json['related_document'],
  );
  final duplicateOf = switch (json['result_data']) {
    {'duplicate_of': final Object id} => _documentId(id),
    _ => null,
  };
  final duplicateText =
      result is String && result.toLowerCase().contains('duplicate');
  return switch (status is String ? status.toUpperCase() : null) {
    'SUCCESS' => ProcessingUpdate(
      ProcessingStatus.processed,
      documentId: relatedId,
    ),
    'FAILURE' when duplicateOf != null => ProcessingUpdate(
      ProcessingStatus.skipped,
      documentId: duplicateOf,
    ),
    'FAILURE' when duplicateText => ProcessingUpdate(
      ProcessingStatus.skipped,
      documentId: _documentId(_documentRef.firstMatch(result)?.group(1)),
    ),
    'FAILURE' || 'REVOKED' => const ProcessingUpdate(ProcessingStatus.failed),
    _ => null,
  };
}

/// The `#7` a v9 duplicate's result text names its Document by.
final _documentRef = RegExp(r'#(\d+)');

int? _documentId(Object? value) => switch (value) {
  final int id => id,
  final String id => int.tryParse(id.trim()),
  _ => null,
};
