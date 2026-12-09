import 'dart:io';
import 'dart:typed_data';

import '../../../../core/cache/app_cache.dart';
import '../../../../core/instance/cursor_page.dart';
import '../../../../core/instance/instance_client.dart';
import '../../../../core/instance/instance_error.dart';
import '../../../../core/instance/paperless_ngx_client.dart';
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
import 'paperless_ngx_documents_json.dart';

/// [DocumentsRepository] of a Paperless-ngx Instance, through
/// [PaperlessNgxClient]. Reads only: the Capabilities offer no changes on
/// Paperless-ngx yet, so those methods throw [UnsupportedError].
class PaperlessNgxDocumentsRepository implements DocumentsRepository {
  PaperlessNgxDocumentsRepository({
    required this._client,
    required this._cache,
    this._pinnedDocuments,
  });

  final PaperlessNgxClient _client;
  final AppCache _cache;
  final PinnedDocumentsStore? _pinnedDocuments;

  /// The metadata last read, for the filter counts.
  Future<DocumentMetadata>? _metadata;

  /// `GET /api/documents/`.
  @override
  Future<CursorPage<DocumentRow>> fetchPage(
    DocumentQuery query, {
    String? cursor,
    int limit = DocumentsRepository.pageSize,
  }) => _client.getPage(
    '/api/documents/',
    parseItem: parsePaperlessNgxDocumentRow,
    cursor: cursor,
    limit: limit,
    query: paperlessNgxDocumentQueryParameters(query),
  );

  /// Every page of `/api/tags/`, `/api/correspondents/`,
  /// `/api/document_types/` and `/api/custom_fields/`, read in parallel.
  /// A list the user may not see stays empty.
  @override
  Future<DocumentMetadata> fetchMetadata() {
    final metadata = _fetchMetadata();
    _metadata = metadata;
    // A failed read is not kept for the filter counts.
    metadata.catchError((Object _) {
      if (identical(_metadata, metadata)) _metadata = null;
      return DocumentMetadata.empty;
    });
    return metadata;
  }

  Future<DocumentMetadata> _fetchMetadata() async {
    final (tags, correspondents, documentTypes, customFields) = await (
      _readable('/api/tags/', parsePaperlessNgxMetadataItem),
      _readable('/api/correspondents/', parsePaperlessNgxMetadataItem),
      _readable('/api/document_types/', parsePaperlessNgxMetadataItem),
      _readable('/api/custom_fields/', parsePaperlessNgxCustomFieldDefinition),
    ).wait;
    return DocumentMetadata(
      tags: tags,
      correspondents: correspondents,
      documentTypes: documentTypes,
      customFields: customFields,
    );
  }

  /// Every entry of the list at [path]; empty when the user lacks the
  /// permission to view it.
  Future<List<T>> _readable<T>(
    String path,
    T? Function(Object? json) parseItem,
  ) async {
    try {
      return await _client.getAllPages(path, parseItem: parseItem, quiet: true);
    } on ForbiddenError {
      return const [];
    }
  }

  /// Paperless-ngx has no facets endpoint: the counts are each item's
  /// global `document_count` (see [paperlessNgxFacets]); the total is the
  /// `count` of a one-Document page of [query].
  @override
  Future<DocumentFacets> fetchFacets(DocumentQuery query) async {
    final (metadata, page) = await (
      _metadata ?? fetchMetadata(),
      fetchPage(query, limit: 1),
    ).wait;
    return paperlessNgxFacets(metadata, query, total: page.count);
  }

  /// `GET /api/documents/<id>/`.
  @override
  Future<DocumentDetail> fetchDocument(int id) async {
    final detail = parsePaperlessNgxDocumentDetail(
      await _client.getJson('/api/documents/$id/'),
    );
    if (detail == null) throw const NotPaperlessAiError();
    return detail;
  }

  @override
  Future<DocumentDetail> updateDocument(int id, DocumentUpdate update) =>
      throw UnsupportedError('Editing Documents on Paperless-ngx');

  @override
  Future<DocumentBulkEditResult> bulkEdit(
    List<int> ids,
    DocumentBulkEdit edit,
  ) => throw UnsupportedError('Bulk editing on Paperless-ngx');

  @override
  Future<void> deleteDocument(int id) =>
      throw UnsupportedError('Deleting Documents on Paperless-ngx');

  @override
  Future<InstanceDownloadedFile> downloadZip(
    List<int> ids, {
    required File target,
    InstanceCancelToken? cancelToken,
    void Function(int received, int total)? onProgress,
  }) => throw UnsupportedError('ZIP downloads on Paperless-ngx');

  /// `GET /api/documents/<id>/download/`, through the cache: the archived,
  /// searchable PDF, or the original file when there is none. Its type is
  /// told from its first bytes (see [DocumentFile.fromBytes]).
  @override
  Future<DocumentFile> file(int id) async {
    final (:bytes, :contentType) = await _cache.readThrough(
      DocumentBinaryCache.fileKey(id),
      fetch: () => _client.getBinary('/api/documents/$id/download/'),
      readPinned: () => _pinnedDocuments?.readFile(id),
    );
    return DocumentFile.fromBytes(bytes, contentType: contentType);
  }

  /// `GET /api/documents/<id>/thumb/` (WebP), through the cache.
  @override
  Future<Uint8List> thumbnail(int id) async => (await _cache.readThrough(
    DocumentBinaryCache.thumbnailKey(id),
    fetch: () => _client.getBinary('/api/documents/$id/thumb/'),
    readPinned: () => _pinnedDocuments?.readThumbnail(id),
  )).bytes;
}
