import '../../../core/instance/instance_client.dart';
import '../../../core/instance/instance_connection.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/paperless_ngx_client.dart';
import '../../documents/data/document_file.dart';
import '../../upload/data/paperless_ai/paperless_ai_upload_json.dart';
import '../../upload/data/upload_repository.dart';

/// The Instance did not take a new file for a Document; the Document keeps
/// the file it had.
class DocumentVersionRefused implements Exception {
  const DocumentVersionRefused([this.reason]);

  final String? reason;

  @override
  String toString() => 'DocumentVersionRefused';
}

/// The Instance may have taken a new file for a Document, or may still
/// refuse it: it could not be asked.
class DocumentVersionUnknown implements Exception {
  const DocumentVersionUnknown();

  @override
  String toString() => 'DocumentVersionUnknown';
}

/// The original file of a Document, and storing a changed one as a new
/// version of it. The Instance keeps the file before. One implementation
/// per Instance Type. Ask `Capabilities.canStoreVersion` first.
abstract interface class DocumentVersions {
  factory DocumentVersions.of(
    InstanceConnection connection, {
    required UploadRepository uploads,
    required Future<void> Function(Duration duration) wait,
  }) => switch (connection) {
    PaperlessAiConnection(:final client) => PaperlessAiDocumentVersions(client),
    PaperlessNgxConnection(:final client) => PaperlessNgxDocumentVersions(
      client,
      uploads: uploads,
      wait: wait,
    ),
  };

  /// The file of Document [id] as it was uploaded, also when there is an
  /// archived PDF of it.
  Future<DocumentFile> original(int id);

  /// Stores [file] as the new current version of Document [id]; completes
  /// once the Instance has it. Throws [DocumentVersionRefused] when it does
  /// not take the file, [DocumentVersionUnknown], or an [InstanceError].
  Future<void> store(int id, UploadFile file);
}

/// [DocumentVersions] of a Paperless-AI Instance (Built-in Archive).
class PaperlessAiDocumentVersions implements DocumentVersions {
  PaperlessAiDocumentVersions(this._client);

  final InstanceClient _client;

  /// `GET /api/documents/<id>/file?original=true`.
  @override
  Future<DocumentFile> original(int id) async {
    final file = await _client.getBinary(
      '/api/documents/$id/file',
      query: {'original': 'true'},
    );
    return DocumentFile.fromBytes(file.bytes, contentType: file.contentType);
  }

  /// `POST /api/documents/<id>/versions` with the file (multipart field
  /// `file`), answered like an upload.
  @override
  Future<void> store(int id, UploadFile file) async {
    final json = await _client.postMultipart(
      '/api/documents/$id/versions',
      files: [('file', file)],
    );
    final result = switch (json) {
      {'results': [final first, ...]} => parsePaperlessAiUploadResult(first),
      _ => null,
    };
    switch (result) {
      case UploadStored():
        return;
      // The same bytes as a version the Document already has.
      case UploadDuplicate(:final documentId) when documentId == id:
        return;
      case UploadRejected(:final reason) || UploadFailed(:final reason):
        throw DocumentVersionRefused(reason);
      case UploadDuplicate() || UploadForwarded():
        throw const DocumentVersionRefused();
      case null:
        throw const NotPaperlessAiError();
    }
  }
}

/// [DocumentVersions] of a Paperless-ngx Instance (3.x).
class PaperlessNgxDocumentVersions implements DocumentVersions {
  PaperlessNgxDocumentVersions(
    this._client, {
    required this._uploads,
    required this._wait,
  });

  final PaperlessNgxClient _client;
  final UploadRepository _uploads;
  final Future<void> Function(Duration duration) _wait;

  static const checkEvery = Duration(seconds: 2);

  /// How often the task is asked for: about five minutes.
  static const maxChecks = 150;

  /// How many checks in a row may fail, as while the device changes networks.
  static const maxFailedChecks = 15;

  /// `GET /api/documents/<id>/download/?original=true`.
  @override
  Future<DocumentFile> original(int id) async {
    final file = await _client.getBinary(
      '/api/documents/$id/download/',
      query: {'original': 'true'},
    );
    return DocumentFile.fromBytes(file.bytes, contentType: file.contentType);
  }

  /// `POST /api/documents/<id>/update_version/` with the file (multipart
  /// field `document`), answered with the UUID of the task that stores it.
  /// The task is followed to its end, so a file it refuses is noticed. A
  /// user who may not see tasks, or a task that takes too long, counts as
  /// stored: the Instance took the file.
  @override
  Future<void> store(int id, UploadFile file) async {
    final Object? json;
    try {
      json = await _client.postMultipart(
        '/api/documents/$id/update_version/',
        files: [('document', file)],
      );
    } on BadRequestError catch (e) {
      throw DocumentVersionRefused(e.message);
    }
    if (json is! String || json.trim().isEmpty) {
      throw const NotPaperlessAiError();
    }
    final target = TaskTarget(json.trim());
    var failedChecks = 0;
    for (var check = 0; check < maxChecks; check++) {
      final ProcessingUpdate? update;
      try {
        update = await _uploads.fetchProcessingUpdate(target);
        failedChecks = 0;
      } on ForbiddenError {
        return;
      } on InstanceError {
        if (++failedChecks == maxFailedChecks) {
          throw const DocumentVersionUnknown();
        }
        await _wait(checkEvery);
        continue;
      }
      switch (update) {
        case null:
          await _wait(checkEvery);
        case ProcessingUpdate(status: ProcessingStatus.processed):
          return;
        // The same bytes as a version the Document already has.
        case ProcessingUpdate(
              status: ProcessingStatus.skipped,
              :final documentId,
            )
            when documentId == id:
          return;
        default:
          throw const DocumentVersionRefused();
      }
    }
  }
}
