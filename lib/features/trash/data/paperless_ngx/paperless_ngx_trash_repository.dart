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

  /// `GET /api/trash/`, one page of [limit], with `settings.trash_delay`
  /// from `GET /api/ui_settings/` for when each Document is emptied from
  /// the trash. Paperless-ngx tells nobody who deleted a Document.
  @override
  Future<List<TrashedDocument>> fetchTrash({
    int limit = TrashRepository.maxLimit,
  }) async {
    final (page, profile) = await (
      _client.getPage<Object>(
        '/api/trash/',
        parseItem: (json) => json,
        limit: limit,
      ),
      PaperlessNgxAuth(_client).fetchProfile(quiet: true),
    ).wait;
    return [
      for (final json in page.items)
        ?parsePaperlessNgxTrashedDocument(
          json,
          trashDelayDays: profile.trashDelayDays,
        ),
    ];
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
