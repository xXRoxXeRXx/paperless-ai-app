import '../../../../core/cache/app_cache.dart';
import '../../../../core/instance/instance_error.dart';
import '../../../../core/instance/paperless_ngx_auth.dart';
import '../../../../core/instance/paperless_ngx_client.dart';
import '../../../documents/data/document_binary_cache.dart';
import '../../../documents/data/paperless_ngx/paperless_ngx_documents_json.dart';
import '../trash_repository.dart';
import '../trashed_document.dart';

/// [TrashRepository] of a Paperless-ngx Instance, through
/// [PaperlessNgxClient].
///
/// Paperless-ngx lists only the Documents the user owns or that have no
/// owner, and acts on all given Documents or none: a refusal throws, a
/// refusal for lack of permission as [NoSelectedDocumentPermissionError].
class PaperlessNgxTrashRepository implements TrashRepository {
  PaperlessNgxTrashRepository({required this._client, required this._cache});

  final PaperlessNgxClient _client;
  final AppCache _cache;

  /// `GET /api/trash/`, one page of [limit] and its `count`, with
  /// `settings.trash_delay` from `GET /api/ui_settings/` for when each
  /// Document is emptied from the trash. Paperless-ngx tells nobody who
  /// deleted a Document.
  @override
  Future<TrashPage> fetchTrash({int limit = TrashRepository.maxLimit}) async {
    final (page, profile) = await (
      _client.getPage<Object>(
        '/api/trash/',
        parseItem: (json) => json,
        limit: limit,
      ),
      PaperlessNgxAuth(_client).fetchProfile(quiet: true),
    ).wait;
    final items = [
      for (final json in page.items)
        ?parsePaperlessNgxTrashedDocument(
          json,
          trashDelayDays: profile.trashDelayDays,
        ),
    ];
    final count = page.count ?? 0;
    return TrashPage(
      items: items,
      total: count > items.length ? count : items.length,
    );
  }

  /// `POST /api/trash/` with `action: restore`.
  @override
  Future<TrashActionResult> restore(List<int> ids) => _act('restore', ids);

  /// `POST /api/trash/` with `action: empty` and the ids, then their
  /// cached files and thumbnails removed from the device.
  @override
  Future<TrashActionResult> purge(List<int> ids) async {
    final result = await _act('empty', ids);
    for (final id in result.succeeded) {
      await _cache.removeDocumentBinaries(id);
    }
    return result;
  }

  /// `POST /api/trash/` with `action: empty` and no ids: Paperless-ngx
  /// empties every Document the user sees in the trash, the same ones
  /// [fetchTrash] lists page by page, and answers their `doc_ids`, whose
  /// cached files and thumbnails are then removed from the device.
  /// [listedIds] stand in for an answer without `doc_ids`.
  @override
  Future<TrashActionResult> emptyTrash({required List<int> listedIds}) async {
    final Object? json;
    try {
      json = await _client.postJson('/api/trash/', {'action': 'empty'});
    } on ForbiddenError {
      throw const NoSelectedDocumentPermissionError();
    }
    final docIds = json is Map ? json['doc_ids'] : null;
    final ids = docIds is List
        ? [
            for (final id in docIds)
              if (id is int) id,
          ]
        : listedIds;
    for (final id in ids) {
      await _cache.removeDocumentBinaries(id);
    }
    return TrashActionResult(succeeded: ids, failed: const []);
  }

  Future<TrashActionResult> _act(String action, List<int> ids) async {
    if (ids.isEmpty) {
      return const TrashActionResult(succeeded: [], failed: []);
    }
    try {
      await _client.postJson('/api/trash/', {
        'action': action,
        'documents': ids,
      });
    } on ForbiddenError {
      throw const NoSelectedDocumentPermissionError();
    }
    return TrashActionResult(succeeded: ids, failed: const []);
  }
}

/// One entry of `GET /api/trash/`: a full Document with `deleted_at`; null
/// without a Document id. It leaves the trash [trashDelayDays] after it
/// was deleted.
TrashedDocument? parsePaperlessNgxTrashedDocument(
  Object? json, {
  required int trashDelayDays,
}) {
  final document = parsePaperlessNgxDocumentRow(json);
  if (document == null) return null;
  final deleted = (json as Map)['deleted_at'];
  final deletedAt = deleted is String
      ? DateTime.tryParse(deleted)?.toLocal()
      : null;
  return TrashedDocument(
    document: document,
    deletedAt: deletedAt,
    purgeAt: deletedAt?.add(Duration(days: trashDelayDays)),
  );
}
