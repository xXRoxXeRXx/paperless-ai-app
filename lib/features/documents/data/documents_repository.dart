import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/cache/app_cache.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/cursor_page.dart';
import '../../../core/instance/instance_client.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/pinned_documents/pinned_documents_store.dart';
import 'document.dart';
import 'document_binary_cache.dart';
import 'document_detail.dart';
import 'document_facets.dart';
import 'document_file.dart';
import 'document_metadata.dart';
import 'document_note.dart';
import 'document_query.dart';
import 'document_update.dart';
import 'semantic_match.dart';
import 'share_link.dart';

/// Reads Documents from the Instance: list pages, metadata names and
/// thumbnails. Everything goes through [InstanceClient]; thumbnails are
/// kept in the [AppCache].
class DocumentsRepository {
  DocumentsRepository({
    required this._client,
    required this._cache,
    this._pinnedDocuments,
  });

  /// How many Documents one list page holds, unless a caller asks for
  /// another number.
  static const pageSize = 25;

  /// Maximum number of Documents the Instance includes in one ZIP download.
  static const maxZipDocuments = 1000;

  final InstanceClient _client;
  final AppCache _cache;
  final PinnedDocumentsStore? _pinnedDocuments;

  /// One page of `GET /api/documents` for [query]. Pass the previous
  /// page's [CursorPage.nextCursor] as [cursor] with the same [query].
  Future<CursorPage<DocumentRow>> fetchPage(
    DocumentQuery query, {
    String? cursor,
    int limit = pageSize,
  }) => _client.getPage(
    '/api/documents',
    parseItem: DocumentRow.tryParse,
    cursor: cursor,
    limit: limit,
    query: query.toQueryParameters(),
  );

  /// `GET /api/metadata`: the names of tags, correspondents and document
  /// types.
  Future<DocumentMetadata> fetchMetadata() async =>
      DocumentMetadata.parse(await _client.getJson('/api/metadata'));

  /// `GET /api/documents/facets`: the counts behind the filter options for
  /// the Documents [query] matches. Sort does not matter there.
  Future<DocumentFacets> fetchFacets(DocumentQuery query) async {
    final parameters = query.toQueryParameters()..remove('sort');
    return DocumentFacets.parse(
      await _client.getJson('/api/documents/facets', query: parameters),
    );
  }

  /// `POST /api/rag/search`: Documents whose meaning matches [text], most
  /// relevant first. No pagination; no Library or filter (the Instance
  /// limits it to what the key may read).
  Future<List<SemanticMatch>> semanticSearch(String text) async =>
      SemanticMatch.parseList(
        await _client.postJson('/api/rag/search', {'query': text}),
      );

  /// `GET /api/documents/<id>`: the metadata of one Document.
  Future<DocumentDetail> fetchDocument(int id) async {
    final detail = DocumentDetail.tryParse(
      await _client.getJson('/api/documents/$id'),
    );
    if (detail == null) throw const NotPaperlessAiError();
    return detail;
  }

  /// `PATCH /api/documents/<id>`: changes the metadata of one Document and
  /// returns it as the Instance stored it.
  Future<DocumentDetail> updateDocument(int id, DocumentUpdate update) async {
    final json = await _client.patchJson('/api/documents/$id', update.toJson());
    final detail = DocumentDetail.tryParse(
      json is Map ? json['document'] : null,
    );
    if (detail == null) throw const NotPaperlessAiError();
    return detail;
  }

  /// `POST /api/documents/bulk` (`action: 'edit'`): applies [edit] to every
  /// Document in [ids] best-effort; the result names those that failed.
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
      'edit': edit.toJson(),
    });
    return DocumentBulkEditResult.parse(ids, json);
  }

  /// `GET /api/share-links`: one page of Share Links across all Documents in
  /// Libraries the caller may edit, newest first (Built-in Archive,
  /// Paperless-AI 4.9.0+).
  Future<CursorPage<ShareLink>> fetchAllShareLinks({
    bool? expired,
    String? cursor,
    int limit = pageSize,
  }) => _client.getPage(
    '/api/share-links',
    parseItem: ShareLink.tryParse,
    cursor: cursor,
    limit: limit,
    query: {if (expired != null) 'expired': '$expired'},
  );

  /// `GET /api/documents/<id>/share-links`: the Share Links of Document
  /// [documentId], newest first.
  Future<List<ShareLink>> fetchShareLinks(int documentId) async {
    final json = await _client.getJson(
      '/api/documents/$documentId/share-links',
    );
    return [
      if (json is List)
        for (final item in json) ?ShareLink.tryParse(item),
    ];
  }

  /// `POST /api/documents/<id>/share-links`: a new Share Link to
  /// [fileVersion] of Document [documentId] that stops working after
  /// [expiresInDays] days, or works until revoked when null.
  Future<ShareLink> createShareLink(
    int documentId, {
    int? expiresInDays,
    ShareLinkFileVersion fileVersion = ShareLinkFileVersion.archive,
  }) async {
    final link = ShareLink.tryParse(
      await _client.postJson('/api/documents/$documentId/share-links', {
        if (expiresInDays != null)
          'expiresInDays': expiresInDays
        else
          'expiresAt': null,
        'fileVersion': fileVersion.name,
      }),
    );
    if (link == null) throw const NotPaperlessAiError();
    return link;
  }

  /// `DELETE /api/share-links/<id>`: revokes a Share Link, so it stops
  /// working at once.
  Future<void> revokeShareLink(int id) =>
      _client.delete('/api/share-links/$id');

  /// `GET /api/documents/<id>/notes`: the notes on Document [documentId],
  /// newest first (Built-in Archive, Paperless-AI 4.8.1+).
  Future<List<DocumentNote>> fetchNotes(int documentId) async {
    final json = await _client.getJson('/api/documents/$documentId/notes');
    return _parseNotes(json);
  }

  /// `POST /api/documents/<id>/notes`: adds a note with [text] to Document
  /// [documentId] and returns the updated list of notes.
  Future<List<DocumentNote>> addNote(int documentId, String text) async {
    final json = await _client.postJson('/api/documents/$documentId/notes', {
      'text': text,
    });
    if (json is! List) throw const NotPaperlessAiError();
    return _parseNotes(json);
  }

  /// `DELETE /api/documents/<id>/notes/<noteId>`: deletes one note from
  /// Document [documentId].
  Future<void> deleteNote(int documentId, int noteId) =>
      _client.delete('/api/documents/$documentId/notes/$noteId');

  static List<DocumentNote> _parseNotes(Object? json) => [
    if (json is List)
      for (final item in json) ?DocumentNote.tryParse(item),
  ];

  /// `DELETE /api/documents/<id>`: permanently deletes one Document on the
  /// Instance and removes its cached file and thumbnail from the device.
  Future<void> deleteDocument(int id) async {
    await _client.delete('/api/documents/$id');
    await _cache.removeDocumentBinaries(id);
  }

  /// `GET /api/documents/download?ids=...&original=true`: streams a ZIP
  /// archive of the original uploaded files for [ids] directly into [target].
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

  /// The file of Document [id], from the [AppCache] or offline pinned store
  /// when available, otherwise from the Instance (and then cached, so
  /// reopening is instant).
  Future<DocumentFile> file(int id) async {
    final (:bytes, :contentType) = await _readThrough(
      DocumentBinaryCache.fileKey(id),
      '/api/documents/$id/file',
      readPinned: () => _pinnedDocuments?.readFile(id),
    );
    return DocumentFile.fromBytes(bytes, contentType: contentType);
  }

  /// The thumbnail of Document [id], from the [AppCache] or offline pinned
  /// store when available, otherwise from the Instance (and then cached).
  Future<Uint8List> thumbnail(int id) async => (await _readThrough(
    DocumentBinaryCache.thumbnailKey(id),
    '/api/documents/$id/thumb',
    readPinned: () => _pinnedDocuments?.readThumbnail(id),
  )).bytes;

  /// The bytes cached under [key], or kept offline for a pinned Document, or
  /// else those at [path] on the Instance, which are then cached. The content
  /// type is known only for bytes that came from the Instance.
  Future<({Uint8List bytes, String? contentType})> _readThrough(
    String key,
    String path, {
    Future<Uint8List?>? Function()? readPinned,
  }) async {
    final cached = await _cache.read(key);
    if (cached != null) return (bytes: cached, contentType: null);
    final pinned = await readPinned?.call();
    if (pinned != null) return (bytes: pinned, contentType: null);
    final file = await _client.getBinary(path);
    await _cache.write(key, file.bytes);
    return (bytes: file.bytes, contentType: file.contentType);
  }
}

/// The repository for the current connection; null while disconnected.
final documentsRepositoryProvider = Provider<DocumentsRepository?>((ref) {
  final client = ref.watch(instanceClientProvider);
  if (client == null) return null;
  return DocumentsRepository(
    client: client,
    cache: ref.watch(appCacheProvider),
    pinnedDocuments: ref.watch(pinnedDocumentsStoreProvider),
  );
});
