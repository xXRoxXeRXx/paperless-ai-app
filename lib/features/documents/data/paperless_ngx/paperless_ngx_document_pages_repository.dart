import 'dart:typed_data';

import '../../../../core/cache/app_cache.dart';
import '../../../../core/instance/instance_error.dart';
import '../../../../core/instance/paperless_ngx_client.dart';
import '../document_binary_cache.dart';
import '../document_pages_repository.dart';

/// [DocumentPagesRepository] of a Paperless-ngx Instance (2.18+), through
/// [PaperlessNgxClient]. The Instance edits the PDF original in its task
/// queue: on 3.x as a new version of the Document, on 2.x in place of the
/// original. Only the Document's owner may; the Instance refuses anyone
/// else with 403.
class PaperlessNgxDocumentPagesRepository implements DocumentPagesRepository {
  PaperlessNgxDocumentPagesRepository({
    required this._client,
    required this._cache,
  });

  final PaperlessNgxClient _client;
  final AppCache _cache;

  /// API v10 (3.x): `POST /api/documents/edit_pdf/` with `documents`,
  /// `operations` and `update_document: true`, answered with the task's
  /// `task_id`. API v9 (2.18–2.20): `POST /api/documents/bulk_edit/` with
  /// `method: edit_pdf` and the same values in `parameters`; 2.x answers
  /// once the original is replaced, without a task, so the archived PDF's
  /// checksum is read before (`GET /api/documents/<id>/metadata/`) to tell
  /// when the Instance has made it again.
  @override
  Future<PageEditResult> editPages(int documentId, List<PageEdit> pages) async {
    final operations = [
      for (final p in pages)
        {'page': p.page, if (p.rotate % 360 != 0) 'rotate': p.rotate % 360},
    ];
    if (_client.apiVersion >= paperlessNgxNewestApiVersion) {
      final json = await _client.postJson('/api/documents/edit_pdf/', {
        'documents': [documentId],
        'operations': operations,
        'update_document': true,
      });
      return PageEditQueued(taskId: _taskId(json));
    }
    final archiveChecksum = await _archiveChecksum(documentId);
    final json = await _client.postJson('/api/documents/bulk_edit/', {
      'documents': [documentId],
      'method': 'edit_pdf',
      'parameters': {'operations': operations, 'update_document': true},
    });
    final taskId = _taskId(json);
    return taskId != null
        ? PageEditQueued(taskId: taskId)
        : PageEditQueued(archiveChecksum: archiveChecksum);
  }

  /// `edit_pdf` as [editPages] does, with each page's part as `doc`,
  /// `update_document: false`, `include_metadata: true` and
  /// `delete_original`: the Instance makes the parts new Documents with
  /// the original's metadata in its task queue. Answered with the task on
  /// 3.x; 2.x answers without one.
  @override
  Future<PageSplitResult> splitPages(
    int documentId,
    List<List<PageEdit>> parts, {
    required bool deleteOriginal,
  }) async {
    final operations = [
      for (final (doc, part) in parts.indexed)
        for (final p in part)
          {
            'page': p.page,
            if (p.rotate % 360 != 0) 'rotate': p.rotate % 360,
            'doc': doc,
          },
    ];
    final values = {
      'operations': operations,
      'update_document': false,
      'delete_original': deleteOriginal,
      'include_metadata': true,
    };
    final Object? json;
    if (_client.apiVersion >= paperlessNgxNewestApiVersion) {
      json = await _client.postJson('/api/documents/edit_pdf/', {
        'documents': [documentId],
        ...values,
      });
    } else {
      json = await _client.postJson('/api/documents/bulk_edit/', {
        'documents': [documentId],
        'method': 'edit_pdf',
        'parameters': values,
      });
    }
    return PageSplitQueued(PageEditQueued(taskId: _taskId(json)));
  }

  /// API v10: `POST /api/documents/merge/` with `documents` (in order),
  /// `metadata_document_id` (the first), `delete_originals` and
  /// `archive_fallback: true`; API v9: `bulk_edit` with `method: merge`
  /// and the same values in `parameters`. The Instance names the new
  /// Document itself, so [title] is not sent.
  @override
  Future<PageMergeResult> mergeDocuments(
    List<int> ids, {
    String? title,
    required bool deleteOriginals,
  }) async {
    final values = {
      'metadata_document_id': ids.first,
      'delete_originals': deleteOriginals,
      'archive_fallback': true,
    };
    final Object? json;
    if (_client.apiVersion >= paperlessNgxNewestApiVersion) {
      json = await _client.postJson('/api/documents/merge/', {
        'documents': ids,
        ...values,
      });
    } else {
      json = await _client.postJson('/api/documents/bulk_edit/', {
        'documents': ids,
        'method': 'merge',
        'parameters': values,
      });
    }
    return PageMergeQueued(PageEditQueued(taskId: _taskId(json)));
  }

  /// `GET /api/tasks/?task_id=<uuid>` for a task, else
  /// `GET /api/documents/<id>/metadata/` until the archived PDF changed.
  @override
  Future<PageEditProgress> checkProgress(
    int documentId,
    PageEditQueued queued,
  ) async {
    if (queued.taskId case final taskId?) {
      final json = await _client.getJson(
        '/api/tasks/',
        query: {'task_id': taskId},
      );
      final tasks = switch (json) {
        final List list => list,
        {'results': final List list} => list,
        _ => throw const NotPaperlessAiError(),
      };
      // Not listed yet: the queue has not taken it.
      if (tasks.isEmpty) return const PageEditRunning();
      return parsePaperlessNgxPageEditTask(tasks.first);
    }
    if (queued.archiveChecksum case final before?) {
      final now = await _archiveChecksum(documentId);
      return now != null && now != before
          ? const PageEditDone()
          : const PageEditRunning();
    }
    return const PageEditDone();
  }

  /// Paperless-ngx keeps no version the app could go back to.
  @override
  Future<void> undo(int documentId, PageEditStored stored) =>
      throw UnsupportedError('Paperless-ngx has no Undo for edited pages');

  /// `GET /api/documents/<id>/download/` and `/thumb/` into the cache.
  @override
  Future<Uint8List?> refreshFiles(int documentId) async {
    await _cache.removeDocumentBinaries(documentId);
    final Uint8List file;
    try {
      file = (await _client.getBinary('/api/documents/$documentId/download/'))
          .bytes;
      await _cache.write(DocumentBinaryCache.fileKey(documentId), file);
    } on Object {
      // Read again when next opened.
      return null;
    }
    try {
      final thumb = await _client.getBinary(
        '/api/documents/$documentId/thumb/',
      );
      await _cache.write(
        DocumentBinaryCache.thumbnailKey(documentId),
        thumb.bytes,
      );
    } on Object {
      // Read again when next shown.
    }
    return file;
  }

  /// `archive_checksum` of the Document's metadata; null without an
  /// archived PDF.
  Future<String?> _archiveChecksum(int documentId) async {
    final json = await _client.getJson('/api/documents/$documentId/metadata/');
    return switch (json) {
      {'archive_checksum': final String checksum} when checksum.isNotEmpty =>
        checksum,
      _ => null,
    };
  }

  static String? _taskId(Object? json) => switch (json) {
    {'task_id': final String id} when id.isNotEmpty => id,
    _ => null,
  };
}

/// How the Paperless-ngx task of an edit stands: `SUCCESS` is done,
/// `FAILURE` and `REVOKED` failed (with the task's `result` in API v9, or
/// `result_message` in v10), anything else is still running. v10 writes
/// the status in lower case.
PageEditProgress parsePaperlessNgxPageEditTask(Object? json) {
  if (json is! Map) return const PageEditRunning();
  final status = json['status'];
  final message = switch (json['result'] ?? json['result_message']) {
    final String text when text.trim().isNotEmpty => text.trim(),
    _ => null,
  };
  return switch (status is String ? status.toUpperCase() : null) {
    'SUCCESS' => const PageEditDone(),
    'FAILURE' || 'REVOKED' => PageEditFailed(message),
    _ => const PageEditRunning(),
  };
}
