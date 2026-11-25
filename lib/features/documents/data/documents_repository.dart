import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/cache/app_cache.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/cursor_page.dart';
import '../../../core/instance/instance_client.dart';
import '../../../core/instance/instance_error.dart';
import 'document.dart';
import 'document_detail.dart';
import 'document_facets.dart';
import 'document_file.dart';
import 'document_metadata.dart';
import 'document_query.dart';
import 'semantic_hit.dart';

/// Reads Documents from the Instance: list pages, metadata names and
/// thumbnails. Everything goes through [InstanceClient]; thumbnails are
/// kept in the [AppCache].
class DocumentsRepository {
  DocumentsRepository({required this._client, required this._cache});

  final InstanceClient _client;
  final AppCache _cache;

  /// One page of `GET /api/documents` for [query]. Pass the previous
  /// page's [CursorPage.nextCursor] as [cursor] with the same [query].
  Future<CursorPage<DocumentRow>> fetchPage(
    DocumentQuery query, {
    String? cursor,
    int limit = 25,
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
  Future<List<SemanticHit>> semanticSearch(String text) async =>
      SemanticHit.parseList(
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

  /// The file of Document [id], from the [AppCache] when it holds it,
  /// otherwise from the Instance (and then cached, so reopening is
  /// instant).
  Future<DocumentFile> file(int id) async {
    final key = 'file/$id';
    final cached = await _cache.read(key);
    if (cached != null) return DocumentFile.fromBytes(cached);
    final file = await _client.getBinary('/api/documents/$id/file');
    await _cache.write(key, file.bytes);
    return DocumentFile.fromBytes(file.bytes, contentType: file.contentType);
  }

  /// The thumbnail of Document [id], from the [AppCache] when it holds it,
  /// otherwise from the Instance (and then cached).
  Future<Uint8List> thumbnail(int id) async {
    final key = 'thumb/$id';
    final cached = await _cache.read(key);
    if (cached != null) return cached;
    final file = await _client.getBinary('/api/documents/$id/thumb');
    await _cache.write(key, file.bytes);
    return file.bytes;
  }
}

/// The repository for the current connection; null while disconnected.
final documentsRepositoryProvider = Provider<DocumentsRepository?>((ref) {
  final client = ref.watch(instanceClientProvider);
  if (client == null) return null;
  return DocumentsRepository(
    client: client,
    cache: ref.watch(appCacheProvider),
  );
});
