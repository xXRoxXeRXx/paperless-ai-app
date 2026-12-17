import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../../../../core/cache/app_cache.dart';
import '../../../../core/instance/cursor_page.dart';
import '../../../../core/instance/instance_client.dart';
import '../../../../core/instance/instance_error.dart';
import '../../../../core/pinned_documents/pinned_documents_store.dart';
import '../document.dart';
import '../document_binary_cache.dart';
import '../document_detail.dart';
import '../document_facets.dart';
import '../document_file.dart';
import '../document_metadata.dart';
import '../document_query.dart';
import '../document_update.dart';
import '../documents_repository.dart';
import '../saved_view.dart';
import 'paperless_ai_documents_json.dart';
import 'paperless_ai_saved_views_json.dart';

/// [DocumentsRepository] of a Paperless-AI Instance, through
/// [InstanceClient].
class PaperlessAiDocumentsRepository implements DocumentsRepository {
  PaperlessAiDocumentsRepository({
    required this._client,
    required this._cache,
    this._pinnedDocuments,
  });

  final InstanceClient _client;
  final AppCache _cache;
  final PinnedDocumentsStore? _pinnedDocuments;

  /// `GET /api/documents/download` refuses more than 1000 Documents.
  @override
  int? get maxZipDocuments => 1000;

  /// `GET /api/documents`.
  @override
  Future<CursorPage<DocumentRow>> fetchPage(
    DocumentQuery query, {
    String? cursor,
    int limit = DocumentsRepository.pageSize,
  }) => _client.getPage(
    '/api/documents',
    parseItem: parsePaperlessAiDocumentRow,
    cursor: cursor,
    limit: limit,
    query: paperlessAiDocumentQueryParameters(query),
  );

  /// `GET /api/documents` with the view's filter as it is stored.
  @override
  Future<CursorPage<DocumentRow>> fetchSavedViewPage(
    SavedViewQuery query, {
    String? cursor,
    int limit = DocumentsRepository.pageSize,
  }) => _client.getPage(
    '/api/documents',
    parseItem: parsePaperlessAiDocumentRow,
    cursor: cursor,
    limit: limit,
    query: query.parameters,
  );

  /// `GET /api/saved-views`: a key without a user gets none.
  @override
  Future<List<SavedView>> fetchSavedViews() async {
    final json = await _client.getJson('/api/saved-views');
    return [
      if (json is List)
        for (final item in json) ?parsePaperlessAiSavedView(item),
    ];
  }

  /// `POST /api/saved-views`.
  @override
  Future<SavedView> createSavedView(SavedViewDraft draft) async {
    final json = await _client.postJson(
      '/api/saved-views',
      paperlessAiSavedViewJson(draft),
    );
    return parsePaperlessAiSavedView(json) ??
        (throw const NotPaperlessAiError());
  }

  /// `PATCH /api/saved-views/<id>`: only the user's own views.
  @override
  Future<void> renameSavedView(int id, String name) =>
      _client.patchJson('/api/saved-views/$id', {'name': name.trim()});

  /// `DELETE /api/saved-views/<id>`: only the user's own views.
  @override
  Future<void> deleteSavedView(int id) =>
      _client.delete('/api/saved-views/$id');

  /// `GET /api/metadata` and `GET /api/storage-paths`, read in parallel.
  /// Storage paths stay empty where the Instance offers none: in
  /// Companion Mode it refuses them, and older releases lack the list.
  @override
  Future<DocumentMetadata> fetchMetadata() async {
    final Object? json;
    final List<MetadataItem> storagePaths;
    try {
      (json, storagePaths) = await (
        _client.getJson('/api/metadata'),
        _storagePaths(),
      ).wait;
    } on ParallelWaitError<
      (Object?, List<MetadataItem>?),
      (AsyncError?, AsyncError?)
    > catch (error) {
      // The first failure as it was thrown, as a single read throws it.
      final first = (error.errors.$1 ?? error.errors.$2)!;
      Error.throwWithStackTrace(first.error, first.stackTrace);
    }
    final metadata = parsePaperlessAiDocumentMetadata(json);
    return DocumentMetadata(
      tags: metadata.tags,
      correspondents: metadata.correspondents,
      documentTypes: metadata.documentTypes,
      storagePaths: storagePaths,
      customFields: metadata.customFields,
    );
  }

  Future<List<MetadataItem>> _storagePaths() async {
    try {
      return parsePaperlessAiStoragePaths(
        await _client.getJson('/api/storage-paths', quiet: true),
      );
    } on InstanceError catch (error) {
      if (error is BadRequestError ||
          error is NotFoundError ||
          error is ForbiddenError ||
          error is MissingScopeError) {
        return const [];
      }
      rethrow;
    }
  }

  /// The total of [fetchFacets]: Paperless-AI counts in the same answer.
  @override
  Future<DocumentCount> countDocuments(DocumentQuery query) async {
    final facets = await fetchFacets(query);
    return DocumentCount(facets.total, approximate: facets.totalApproximate);
  }

  /// `GET /api/documents/facets`.
  @override
  Future<DocumentFacets> fetchFacets(DocumentQuery query) async {
    final parameters = paperlessAiDocumentQueryParameters(query)
      ..remove('sort');
    return parsePaperlessAiDocumentFacets(
      await _client.getJson('/api/documents/facets', query: parameters),
    );
  }

  /// `GET /api/documents/<id>`.
  @override
  Future<DocumentDetail> fetchDocument(int id) async {
    final detail = parsePaperlessAiDocumentDetail(
      await _client.getJson('/api/documents/$id'),
    );
    if (detail == null) throw const NotPaperlessAiError();
    return detail;
  }

  /// `PATCH /api/documents/<id>`. Tags, correspondents and document types
  /// go by name: the Instance looks them up in the Document's Library (and
  /// creates a name it does not know). Custom Fields go by name as text
  /// (`customFields`), merged into the Document's; a value the Instance
  /// cannot convert is left out of the save and named in the notes.
  @override
  Future<DocumentUpdateResult> updateDocument(
    int id,
    DocumentUpdate update,
  ) async {
    final json = await _client.patchJson(
      '/api/documents/$id',
      paperlessAiDocumentUpdateJson(update),
    );
    final detail = parsePaperlessAiDocumentDetail(
      json is Map ? json['document'] : null,
    );
    if (detail == null) throw const NotPaperlessAiError();
    final notes = (json as Map)['notes'];
    return DocumentUpdateResult(
      detail,
      notes: [
        if (notes is List)
          for (final note in notes)
            if (note is String && note.trim().isNotEmpty) note.trim(),
      ],
    );
  }

  /// `POST /api/documents/bulk` (`action: 'edit'`), best-effort per
  /// Document.
  @override
  Future<DocumentBulkEditResult> bulkEdit(
    List<int> ids,
    DocumentBulkEdit edit,
  ) async {
    if (ids.isEmpty) {
      return const DocumentBulkEditResult(succeeded: [], failed: []);
    }
    final json = await _client.postJson('/api/documents/bulk', {
      'ids': ids,
      'action': 'edit',
      'edit': paperlessAiBulkEditJson(edit),
    });
    return parsePaperlessAiBulkEditResult(ids, json);
  }

  /// `DELETE /api/documents/<id>`.
  @override
  Future<void> deleteDocument(int id) async {
    await _client.delete('/api/documents/$id');
    await _cache.removeDocumentBinaries(id);
  }

  /// `GET /api/documents/download?ids=...&original=true`.
  @override
  Future<InstanceDownloadedFile> downloadZip(
    List<int> ids, {
    required File target,
    InstanceCancelToken? cancelToken,
    void Function(int received, int total)? onProgress,
  }) => _client.downloadStream(
    '/api/documents/download',
    target: target,
    query: {'ids': ids.join(','), 'original': 'true'},
    cancelToken: cancelToken,
    onProgress: onProgress,
  );

  /// `GET /api/documents/<id>/file`, through the cache.
  @override
  Future<DocumentFile> file(int id) async {
    final (:bytes, :contentType) = await _cache.readThrough(
      DocumentBinaryCache.fileKey(id),
      fetch: () => _client.getBinary('/api/documents/$id/file'),
      readPinned: () => _pinnedDocuments?.readFile(id),
    );
    return DocumentFile.fromBytes(bytes, contentType: contentType);
  }

  /// `GET /api/documents/<id>/thumb`, through the cache.
  @override
  Future<Uint8List> thumbnail(int id) async => (await _cache.readThrough(
    DocumentBinaryCache.thumbnailKey(id),
    fetch: () => _client.getBinary('/api/documents/$id/thumb'),
    readPinned: () => _pinnedDocuments?.readThumbnail(id),
  )).bytes;
}
