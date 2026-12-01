import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock/day_range.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/instance_client.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/processing_status.dart';
import '../../../core/unset.dart';
import '../../../core/upload/upload_file.dart';
import '../../documents/data/document_metadata.dart';

export '../../../core/instance/processing_status.dart' show ProcessingStatus;
export '../../../core/upload/upload_file.dart';

/// The optional metadata a Document is uploaded with.
///
/// The form tracks chosen items by id (from `GET /api/metadata` and
/// `GET /api/libraries`); `POST /api/documents/upload` expects tag,
/// correspondent and document type **names** (`tags`, `correspondent`,
/// `documentType`) and the Library id as `libraryId`.
class UploadMetadata {
  const UploadMetadata({
    this.title,
    this.created,
    this.tagIds = const [],
    this.correspondentId,
    this.documentTypeId,
    this.libraryId,
    this.tagNames = const [],
    this.correspondentName,
    this.documentTypeName,
  });

  final String? title;

  /// The date the Document was created (only the day counts).
  final DateTime? created;
  final List<int> tagIds;
  final int? correspondentId;
  final int? documentTypeId;

  /// Built-in Archive only: the Library to store the Document in.
  final int? libraryId;

  /// Resolved names sent to `POST /api/documents/upload`.
  final List<String> tagNames;
  final String? correspondentName;
  final String? documentTypeName;

  /// True when any chosen id still needs its name looked up from
  /// [DocumentMetadata] before sending.
  bool get needsNameResolution =>
      (tagIds.isNotEmpty && tagNames.isEmpty) ||
      (correspondentId != null && correspondentName == null) ||
      (documentTypeId != null && documentTypeName == null);

  /// A copy with the given fields changed; the nullable ones are cleared
  /// by an explicit null.
  UploadMetadata copyWith({
    Object? title = unset,
    Object? created = unset,
    List<int>? tagIds,
    Object? correspondentId = unset,
    Object? documentTypeId = unset,
    Object? libraryId = unset,
    List<String>? tagNames,
    Object? correspondentName = unset,
    Object? documentTypeName = unset,
  }) => UploadMetadata(
    title: identical(title, unset) ? this.title : title as String?,
    created: identical(created, unset) ? this.created : created as DateTime?,
    tagIds: tagIds ?? this.tagIds,
    correspondentId: identical(correspondentId, unset)
        ? this.correspondentId
        : correspondentId as int?,
    documentTypeId: identical(documentTypeId, unset)
        ? this.documentTypeId
        : documentTypeId as int?,
    libraryId: identical(libraryId, unset) ? this.libraryId : libraryId as int?,
    tagNames: tagNames ?? this.tagNames,
    correspondentName: identical(correspondentName, unset)
        ? this.correspondentName
        : correspondentName as String?,
    documentTypeName: identical(documentTypeName, unset)
        ? this.documentTypeName
        : documentTypeName as String?,
  );

  /// The same metadata in Library [id]: tags, correspondent and document
  /// type belong to one Library, so they are cleared.
  UploadMetadata inLibrary(int? id) => id == libraryId
      ? this
      : UploadMetadata(title: title, created: created, libraryId: id);

  /// The same metadata with tag [id] added if absent or removed if present.
  UploadMetadata toggleTag(int id) => copyWith(
    tagIds: tagIds.contains(id)
        ? [
            for (final t in tagIds)
              if (t != id) t,
          ]
        : [...tagIds, id],
    tagNames: const [],
  );

  /// Resolves chosen [tagIds], [correspondentId], and [documentTypeId] to
  /// their names in [catalog] so [toFields] sends the names the Instance
  /// expects.
  UploadMetadata resolvedWith(DocumentMetadata catalog) {
    String? findName(List<MetadataItem> items, int? id) {
      if (id == null) return null;
      for (final item in items) {
        if (item.id == id) return item.name;
      }
      return null;
    }

    return copyWith(
      tagNames: tagNames.isNotEmpty
          ? tagNames
          : [for (final id in tagIds) ?findName(catalog.tags, id)],
      correspondentName:
          correspondentName ??
          findName(catalog.correspondents, correspondentId),
      documentTypeName:
          documentTypeName ?? findName(catalog.documentTypes, documentTypeId),
    );
  }

  /// The form fields of `POST /api/documents/upload`; empty ones are left
  /// out.
  Map<String, List<String>> toFields() {
    final title = this.title?.trim();
    final created = this.created;
    final correspondent = correspondentName?.trim();
    final documentType = documentTypeName?.trim();
    final tags = [
      for (final name in tagNames)
        if (name.trim().isNotEmpty) name.trim(),
    ];
    return {
      if (title != null && title.isNotEmpty) 'title': [title],
      if (created != null) 'created': [DayRange.format(created)],
      if (tags.isNotEmpty) 'tags': tags,
      if (correspondent != null && correspondent.isNotEmpty)
        'correspondent': [correspondent],
      if (documentType != null && documentType.isNotEmpty)
        'documentType': [documentType],
      if (libraryId != null) 'libraryId': ['$libraryId'],
    };
  }
}

/// What the Instance did with one uploaded file.
sealed class UploadResult {
  const UploadResult();

  /// Parses one entry of the upload answer's `results`; null when it is
  /// none of the known results.
  static UploadResult? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = switch (json['documentId'] ?? json['document_id']) {
      final int id => id,
      _ => null,
    };
    final message = switch (json['error'] ?? json['reason']) {
      final String m when m.isNotEmpty => m,
      _ => null,
    };
    return switch (json['status']) {
      'stored' when id != null => UploadStored(id),
      'duplicate' => UploadDuplicate(id),
      'rejected' => UploadRejected(message),
      'failed' => UploadFailed(message),
      'forwarded' => const UploadForwarded(),
      _ => null,
    };
  }
}

/// Stored as a new Document in the Built-in Archive; it is processed
/// afterwards (see its Processing Status).
class UploadStored extends UploadResult {
  const UploadStored(this.documentId);
  final int documentId;
}

/// The Instance already holds this file.
class UploadDuplicate extends UploadResult {
  const UploadDuplicate(this.documentId);

  /// The Document that holds it, when the Instance named it.
  final int? documentId;
}

/// The Instance does not accept the file, for example its type.
class UploadRejected extends UploadResult {
  const UploadRejected(this.reason);
  final String? reason;
}

/// The Instance accepted the file but could not store it. Retrying may
/// help.
class UploadFailed extends UploadResult {
  const UploadFailed(this.reason);
  final String? reason;
}

/// Companion Mode: handed on to Paperless-ngx, which processes it on its
/// own. There is nothing to follow.
class UploadForwarded extends UploadResult {
  const UploadForwarded();
}

/// Adds Documents to the Instance and reads their Processing Status.
class UploadRepository {
  UploadRepository({required this._client});

  final InstanceClient _client;

  /// `POST /api/documents/upload` with one [file] (multipart field `file`)
  /// and [metadata]. Sends [idempotencyKey] as `Idempotency-Key`: a retry
  /// of the same file with the same key never creates a second Document.
  ///
  /// [onProgress] gets the share sent so far, from 0 to 1. Throws an
  /// [InstanceError] when the request fails.
  ///
  /// The Instance answers `{"results": [...]}` with one entry per file:
  /// `status` (`stored`, `duplicate`, `rejected`, `failed`, `forwarded`)
  /// and, where it applies, `documentId` or `error`. One file per request
  /// gives each file its own progress, result and retry.
  Future<UploadResult> upload(
    UploadFile file,
    UploadMetadata metadata, {
    required String idempotencyKey,
    void Function(double sent)? onProgress,
  }) async {
    final json = await _client.postMultipart(
      '/api/documents/upload',
      fields: metadata.toFields(),
      files: [('file', file)],
      headers: {'Idempotency-Key': idempotencyKey},
      onSendProgress: onProgress == null
          ? null
          : (sent, total) => onProgress(total <= 0 ? 0 : sent / total),
    );
    final results = json is Map ? json['results'] : null;
    final result = results is List && results.isNotEmpty
        ? UploadResult.tryParse(results.first)
        : null;
    if (result == null) throw const NotPaperlessAiError();
    return result;
  }

  /// The Processing Status of Document [documentId] from
  /// `GET /api/documents/<id>`; null while it is still pending.
  Future<ProcessingStatus?> fetchStatus(int documentId) async {
    final json = await _client.getJson('/api/documents/$documentId');
    if (json is! Map || json['id'] is! int) throw const NotPaperlessAiError();
    return ProcessingStatus.tryParse(json['status']);
  }
}

/// The repository for the current connection; null while disconnected.
final uploadRepositoryProvider = Provider<UploadRepository?>((ref) {
  final client = ref.watch(instanceClientProvider);
  if (client == null) return null;
  return UploadRepository(client: client);
});
