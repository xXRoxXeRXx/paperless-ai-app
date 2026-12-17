import 'dart:io';
import 'dart:typed_data';

import '../../../../core/cache/app_cache.dart';
import '../../../../core/clock/iso_day.dart';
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
import '../saved_view.dart';
import '../../../metadata/data/metadata_repository.dart';
import '../../../metadata/data/paperless_ngx/paperless_ngx_metadata_repository.dart';
import 'paperless_ngx_documents_json.dart';
import 'paperless_ngx_saved_views_json.dart';

/// [DocumentsRepository] of a Paperless-ngx Instance, through
/// [PaperlessNgxClient].
class PaperlessNgxDocumentsRepository implements DocumentsRepository {
  PaperlessNgxDocumentsRepository({
    required this._client,
    required this._cache,
    this._pinnedDocuments,
  });

  final PaperlessNgxClient _client;
  final AppCache _cache;
  final PinnedDocumentsStore? _pinnedDocuments;

  late final _metadataRepository = PaperlessNgxMetadataRepository(_client);

  /// `bulk_download` sets no limit.
  @override
  int? get maxZipDocuments => null;

  /// The metadata last read, for the filter counts and for names in an
  /// edit.
  Future<DocumentMetadata>? _metadata;

  /// `GET /api/documents/`, with only the [paperlessNgxDocumentRowFields].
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
    query: {
      ...paperlessNgxDocumentQueryParameters(query),
      'fields': paperlessNgxDocumentRowFields,
    },
  );

  /// `GET /api/documents/` with the parameters the view's rules stand for.
  @override
  Future<CursorPage<DocumentRow>> fetchSavedViewPage(
    SavedViewQuery query, {
    String? cursor,
    int limit = DocumentsRepository.pageSize,
  }) => _client.getPage(
    '/api/documents/',
    parseItem: parsePaperlessNgxDocumentRow,
    cursor: cursor,
    limit: limit,
    query: {...query.parameters, 'fields': paperlessNgxDocumentRowFields},
  );

  /// Every page of `GET /api/saved_views/`; empty without the permission
  /// to view them. From API v10 on, which views are in the sidebar is in
  /// the user's UI settings (`GET /api/ui_settings/`), read only then.
  @override
  Future<List<SavedView>> fetchSavedViews() async {
    final List<Object?> views;
    try {
      views = await _client.getAllPages(
        '/api/saved_views/',
        parseItem: (json) => json,
        quiet: true,
      );
    } on ForbiddenError {
      return const [];
    }
    final sidebar = views.isEmpty || paperlessNgxSavedViewsCarrySidebar(views)
        ? const <int>{}
        : await _sidebarViewIds();
    return [
      for (final view in views)
        ?parsePaperlessNgxSavedView(view, sidebarViewIds: sidebar),
    ];
  }

  /// `POST /api/saved_views/`; the user becomes its owner.
  @override
  Future<SavedView> createSavedView(SavedViewDraft draft) async {
    final json = await _client.postJson(
      '/api/saved_views/',
      paperlessNgxSavedViewJson(draft),
    );
    return parsePaperlessNgxSavedView(json) ??
        (throw const NotPaperlessAiError());
  }

  /// `PATCH /api/saved_views/<id>/`.
  @override
  Future<void> renameSavedView(int id, String name) =>
      _client.patchJson('/api/saved_views/$id/', {'name': name.trim()});

  /// `DELETE /api/saved_views/<id>/`.
  @override
  Future<void> deleteSavedView(int id) =>
      _client.delete('/api/saved_views/$id/');

  /// The views in the user's sidebar; none when the UI settings cannot be
  /// read, which only changes their order.
  Future<Set<int>> _sidebarViewIds() async {
    try {
      return parsePaperlessNgxSidebarViewIds(
        await _client.getJson('/api/ui_settings/', quiet: true),
      );
    } on InstanceError {
      return const {};
    }
  }

  /// Every page of `/api/tags/`, `/api/correspondents/`,
  /// `/api/document_types/`, `/api/storage_paths/` and
  /// `/api/custom_fields/`, read in parallel.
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
    final (
      tags,
      correspondents,
      documentTypes,
      storagePaths,
      customFields,
    ) = await (
      _readable('/api/tags/', parsePaperlessNgxMetadataItem),
      _readable('/api/correspondents/', parsePaperlessNgxMetadataItem),
      _readable('/api/document_types/', parsePaperlessNgxMetadataItem),
      _readable('/api/storage_paths/', parsePaperlessNgxMetadataItem),
      _readable('/api/custom_fields/', parsePaperlessNgxCustomFieldDefinition),
    ).wait;
    return DocumentMetadata(
      tags: tags,
      correspondents: correspondents,
      documentTypes: documentTypes,
      storagePaths: storagePaths,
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

  /// The `count` of a one-Document page of [query] holding only its id:
  /// no counts per tag and no names, which cost the Instance far more.
  @override
  Future<DocumentCount> countDocuments(DocumentQuery query) async {
    final page = await _client.getJson(
      '/api/documents/',
      query: {
        ...paperlessNgxDocumentQueryParameters(query)..remove('ordering'),
        'page_size': '1',
        'fields': 'id',
      },
    );
    final count = page is Map ? page['count'] : null;
    return DocumentCount(count is int ? count : null);
  }

  /// Exact counts for [query], from a one-Document page of it that gives
  /// the `count`. API v10 adds the counts of tags, correspondents and
  /// document types to that page (`include_selection_data`); v9 lists the
  /// ids of every matching Document in `all` instead, whose counts
  /// `POST /api/documents/selection_data/` reads. Without filters each
  /// item's global `document_count` is exact already and none of this is
  /// asked. When it fails, the global counts stand in as an upper bound
  /// (see [paperlessNgxFacets]).
  @override
  Future<DocumentFacets> fetchFacets(DocumentQuery query) async {
    final filtered = paperlessNgxQueryIsFiltered(query);
    final (metadata, page) = await (
      _metadata ?? fetchMetadata(),
      _client.getJson(
        '/api/documents/',
        query: {
          ...paperlessNgxDocumentQueryParameters(query),
          'page_size': '1',
          'fields': 'id',
          if (filtered) 'include_selection_data': 'true',
        },
      ),
    ).wait;
    final total = page is Map && page['count'] is int
        ? page['count'] as int
        : null;
    final fallback = paperlessNgxFacets(metadata, query, total: total);
    if (!filtered) return fallback;
    final inline = page is Map ? page['selection_data'] : null;
    if (inline != null) {
      return parsePaperlessNgxSelectionData(inline, total: total) ?? fallback;
    }
    final all = page is Map ? page['all'] : null;
    if (all is! List) return fallback;
    final ids = [for (final id in all) ?(id is int ? id : null)];
    if (ids.isEmpty) return DocumentFacets(total: total);
    try {
      final selection = await _client.postJson(
        '/api/documents/selection_data/',
        {'documents': ids},
        quiet: true,
      );
      return parsePaperlessNgxSelectionData(selection, total: total) ??
          fallback;
    } on InstanceError {
      return fallback;
    }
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

  /// `PATCH /api/documents/<id>/` with the changed fields only, then the
  /// Document read again: the answer carries `permissions` instead of
  /// `user_can_change`.
  ///
  /// [DocumentUpdate] names correspondent, document type and tags (the
  /// storage path goes by id already); Paperless-ngx takes ids, looked up in the metadata. A name it does not
  /// know is created first with Auto matching, as the Paperless-ngx web
  /// app does; that needs the user's permission to add such items, else
  /// the Instance refuses (403). Tags are sent as the full list, which
  /// replaces the Document's tags.
  ///
  /// Throws [NoDocumentPermissionError] when the Document's own
  /// permissions refuse the change.
  ///
  /// Custom Fields go as the complete `custom_fields` list, which replaces
  /// the Document's: its values as read just before, with the edits
  /// applied (`null` clears a value, a removed field is left out). A value
  /// Paperless-ngx refuses fails the whole change with
  /// [CustomFieldRejectedError].
  @override
  Future<DocumentUpdateResult> updateDocument(
    int id,
    DocumentUpdate update,
  ) async {
    final needsNames =
        update.correspondent?.name != null ||
        update.documentType?.name != null ||
        (update.tags?.isNotEmpty ?? false);
    final metadata = needsNames
        ? await (_metadata ?? fetchMetadata())
        : DocumentMetadata.empty;
    var createdItem = false;

    Future<int?> idFor(
      MetadataKind kind,
      List<MetadataItem> items,
      String? name,
    ) async {
      if (name == null) return null;
      final known = items.where((i) => i.name == name).firstOrNull;
      if (known != null) return known.id;
      createdItem = true;
      return (await _metadataRepository.create(kind, name: name)).id;
    }

    final body = <String, Object?>{
      'title': ?update.title,
      if (update.created case final created?) 'created': formatIsoDay(created),
      if (update.correspondent case final change?)
        'correspondent': await idFor(
          MetadataKind.correspondents,
          metadata.correspondents,
          change.name,
        ),
      if (update.documentType case final change?)
        'document_type': await idFor(
          MetadataKind.documentTypes,
          metadata.documentTypes,
          change.name,
        ),
      if (update.storagePath case final change?) 'storage_path': change.id,
      if (update.tags case final tags?)
        'tags': [
          for (final name in tags)
            (await idFor(MetadataKind.tags, metadata.tags, name))!,
        ],
    };
    final customFields = switch (update.customFields) {
      final edits? when edits.isNotEmpty => paperlessNgxCustomFieldsJson(
        (await fetchDocument(id)).customFields,
        edits,
      ),
      _ => null,
    };
    if (customFields != null) body['custom_fields'] = customFields;
    // A created item is missing from the metadata read before.
    if (createdItem) _metadata = null;
    try {
      await _client.patchJson('/api/documents/$id/', body);
    } on ForbiddenError {
      throw const NoDocumentPermissionError();
    } on BadRequestError catch (error) {
      if (customFields == null) rethrow;
      final rejected = rejectedPaperlessNgxCustomField(
        error.body,
        customFields,
      );
      if (rejected == null) rethrow;
      throw CustomFieldRejectedError(rejected);
    }
    return DocumentUpdateResult(await fetchDocument(id));
  }

  /// `POST /api/documents/bulk_edit/`, once per kind of change in [edit]:
  /// `modify_tags`, `set_correspondent`, `set_document_type`,
  /// `set_storage_path`. Names are turned into ids through the metadata; bulk edits only offer names
  /// that exist.
  ///
  /// Paperless-ngx changes all Documents or none: a refusal (403, 400) or
  /// a name the metadata does not know fails every Document, with the
  /// reason as [DocumentBulkEditResult.failure]. Paperless-ngx 3.x runs
  /// the edit as a task and answers before it is done; the task is not
  /// followed.
  @override
  Future<DocumentBulkEditResult> bulkEdit(
    List<int> ids,
    DocumentBulkEdit edit,
  ) async {
    if (ids.isEmpty) {
      return const DocumentBulkEditResult(succeeded: [], failed: []);
    }
    final metadata = await (_metadata ?? fetchMetadata());
    final calls = <(String, Map<String, Object?>)>[];
    try {
      int? idOf(List<MetadataItem> items, String? name) {
        if (name == null) return null;
        final item = items.where((i) => i.name == name).firstOrNull;
        if (item == null) throw const NotFoundError();
        return item.id;
      }

      if (edit.addTags.isNotEmpty || edit.removeTags.isNotEmpty) {
        calls.add((
          'modify_tags',
          {
            'add_tags': [for (final n in edit.addTags) idOf(metadata.tags, n)!],
            'remove_tags': [
              for (final n in edit.removeTags) idOf(metadata.tags, n)!,
            ],
          },
        ));
      }
      if (edit.correspondent case final change?) {
        calls.add((
          'set_correspondent',
          {'correspondent': idOf(metadata.correspondents, change.name)},
        ));
      }
      if (edit.documentType case final change?) {
        calls.add((
          'set_document_type',
          {'document_type': idOf(metadata.documentTypes, change.name)},
        ));
      }
      if (edit.storagePath case final change?) {
        calls.add(('set_storage_path', {'storage_path': change.id}));
      }
      for (final (method, parameters) in calls) {
        await _client.postJson('/api/documents/bulk_edit/', {
          'documents': ids,
          'method': method,
          'parameters': parameters,
        });
      }
    } on InstanceError catch (error) {
      if (error is! ForbiddenError &&
          error is! BadRequestError &&
          error is! NotFoundError) {
        rethrow;
      }
      return DocumentBulkEditResult(
        succeeded: const [],
        failed: ids,
        failure: error is ForbiddenError
            ? const NoSelectedDocumentPermissionError()
            : error,
      );
    }
    return DocumentBulkEditResult(succeeded: ids, failed: const []);
  }

  /// `DELETE /api/documents/<id>/` (204): the Document goes to
  /// Paperless-ngx's trash. Its cached file and thumbnail are removed from
  /// the device. Paperless-ngx tells no per-Document delete permission in
  /// advance; a refusal throws [NoDocumentPermissionError].
  @override
  Future<void> deleteDocument(int id) async {
    try {
      await _client.delete('/api/documents/$id/');
    } on ForbiddenError {
      throw const NoDocumentPermissionError();
    }
    await _cache.removeDocumentBinaries(id);
  }

  /// `POST /api/documents/bulk_download/` for the original files, streamed
  /// into [target]. Paperless-ngx refuses the whole archive (403) when the
  /// user may not view one of the Documents: thrown as
  /// [NoSelectedDocumentPermissionError].
  @override
  Future<InstanceDownloadedFile> downloadZip(
    List<int> ids, {
    required File target,
    InstanceCancelToken? cancelToken,
    void Function(int received, int total)? onProgress,
  }) async {
    try {
      return await _client.postForDownload(
        '/api/documents/bulk_download/',
        {'documents': ids, 'content': 'originals'},
        target: target,
        cancelToken: cancelToken,
        onProgress: onProgress,
      );
    } on ForbiddenError {
      throw const NoSelectedDocumentPermissionError();
    }
  }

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
