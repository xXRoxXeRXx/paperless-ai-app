import 'dart:typed_data';

import '../../../../core/cache/app_cache.dart';
import '../../../../core/instance/instance_client.dart';
import '../../../../core/instance/instance_error.dart';
import '../document_binary_cache.dart';
import '../document_file.dart';
import '../document_pages_repository.dart';

/// [DocumentPagesRepository] of a Paperless-AI Instance (Built-in Archive,
/// 4.8.2+), through [InstanceClient]. An edit is stored at once as a new
/// version of the Document; the version before stays, so Undo makes it
/// current again.
class PaperlessAiDocumentPagesRepository implements DocumentPagesRepository {
  PaperlessAiDocumentPagesRepository({
    required this._client,
    required this._cache,
  });

  final InstanceClient _client;
  final AppCache _cache;

  /// `POST`s a change to Documents; see [sendPageRequest].
  Future<Object?> _post(String path, Object? body) => sendPageRequest(
    () => _client.postJson(path, body, receiveTimeout: pageRequestTimeout),
  );

  /// `GET /api/documents/<id>/file`; the revision is the `current_version`
  /// of `GET /api/documents/<id>`, read first: a change between the two
  /// is then found when saving.
  @override
  Future<EditableDocumentFile> loadFile(int documentId) async {
    final version = await _currentVersion(documentId);
    final binary = await _client.getBinary('/api/documents/$documentId/file');
    await _cache.replaceDocumentFile(documentId, binary.bytes);
    return (
      file: DocumentFile.fromBytes(
        binary.bytes,
        contentType: binary.contentType,
      ),
      revision: version?.toString(),
    );
  }

  @override
  Future<String?> readRevision(int documentId) async =>
      (await _currentVersion(documentId))?.toString();

  /// `current_version` of the Document; null when the Instance does not
  /// tell.
  Future<int?> _currentVersion(int documentId) async =>
      switch (await _client.getJson('/api/documents/$documentId')) {
        {'current_version': final int version} => version,
        _ => null,
      };

  static void _checkRevision(String? expected, int? version) {
    if (expected != null && version != null && expected != '$version') {
      throw const DocumentFileChangedError();
    }
  }

  /// `GET /api/documents/<id>` for the version that is current now, then
  /// `POST /api/documents/<id>/pages` with `{pages: [{page, rotate?}]}`.
  @override
  Future<PageEditResult> editPages(
    int documentId,
    List<PageEdit> pages, {
    String? revision,
  }) async {
    final previous = await _currentVersion(documentId);
    _checkRevision(revision, previous);
    await _post('/api/documents/$documentId/pages', {
      'pages': [
        for (final p in pages)
          {'page': p.page, if (p.rotate % 360 != 0) 'rotate': p.rotate % 360},
      ],
    });
    return PageEditStored(previousVersion: previous);
  }

  /// `POST /api/documents/<id>/split` with `{parts: [[page, …], …],
  /// deleteOriginal}`, answered with `{documents: [id, …]}`. `/split` does
  /// not turn pages: when a part turns one, the pages are first saved in
  /// their new order and turned as a new version (`/pages`), and the parts
  /// are then given as runs of the new version's pages.
  @override
  Future<PageSplitResult> splitPages(
    int documentId,
    List<List<PageEdit>> parts, {
    required bool deleteOriginal,
    String? revision,
  }) async {
    final turns = parts.any((part) => part.any((p) => p.rotate % 360 != 0));
    // `/split` cannot turn pages: the turned pages are saved as a new
    // version first, split, and the version before made current again, so
    // the original keeps its pages.
    PageEditStored? turned;
    final List<List<int>> numbers;
    if (turns) {
      try {
        turned = await editPages(documentId, [
          for (final part in parts) ...part,
        ], revision: revision) as PageEditStored;
      } on PageAnswerLost catch (error) {
        // Not split, but the pages may have been saved.
        throw PageSplitOriginalChanged(error, splitSent: false);
      }
      var next = 1;
      numbers = [
        for (final part in parts) [for (final _ in part) next++],
      ];
    } else {
      if (revision != null) {
        _checkRevision(revision, await _currentVersion(documentId));
      }
      numbers = [
        for (final part in parts) [for (final p in part) p.page],
      ];
    }
    final Object? json;
    try {
      json = await _post('/api/documents/$documentId/split', {
        'parts': numbers,
        'deleteOriginal': deleteOriginal,
      });
    } catch (error) {
      if (turned != null && !await _restore(documentId, turned)) {
        throw PageSplitOriginalChanged(error);
      }
      rethrow;
    }
    // A trashed original needs no restoring.
    final originalChanged =
        turned != null &&
        !deleteOriginal &&
        !await _restore(documentId, turned);
    final ids = switch (json) {
      {'documents': final List list} => [for (final id in list) ?_id(id)],
      _ => <int>[],
    };
    return PageSplitStored(ids, originalChanged: originalChanged);
  }

  /// Makes the version before [stored] current again; false when that
  /// failed and the Document keeps the edited pages. A Document no longer
  /// there went to the Trash with the split: nothing is left to restore.
  Future<bool> _restore(int documentId, PageEditStored stored) async {
    if (stored.previousVersion == null) return false;
    try {
      await undo(documentId, stored);
      return true;
    } on NotFoundError {
      return true;
    } on Object {
      return false;
    }
  }

  static int? _id(Object? value) => value is int ? value : null;

  /// `POST /api/documents/merge` with `{ids, title?, deleteOriginals}`,
  /// answered with `{documentId}`. All Documents must be in one Library.
  @override
  Future<PageMergeResult> mergeDocuments(
    List<int> ids, {
    String? title,
    required bool deleteOriginals,
  }) async {
    final trimmed = title?.trim();
    final json = await _post('/api/documents/merge', {
      'ids': ids,
      if (trimmed != null && trimmed.isNotEmpty) 'title': trimmed,
      'deleteOriginals': deleteOriginals,
    });
    return switch (json) {
      {'documentId': final int id} => PageMergeStored(id),
      _ => throw const NotPaperlessAiError(),
    };
  }

  /// Never queued: [editPages] answers once the edit is stored.
  @override
  Future<PageEditProgress> checkProgress(
    int documentId,
    PageEditQueued queued,
  ) async => const PageEditDone();

  /// `POST /api/documents/<id>/versions/<previous>/activate`.
  @override
  Future<void> undo(int documentId, PageEditStored stored) async {
    final version = stored.previousVersion;
    if (version == null) throw StateError('No version to go back to');
    await _post(
      '/api/documents/$documentId/versions/$version/activate',
      const <String, Object?>{},
    );
  }

  /// `GET /api/documents/<id>/file` and `/thumb` into the cache.
  @override
  Future<Uint8List?> refreshFiles(int documentId) async {
    await _cache.removeDocumentBinaries(documentId);
    final Uint8List file;
    try {
      file = (await _client.getBinary('/api/documents/$documentId/file')).bytes;
      await _cache.write(DocumentBinaryCache.fileKey(documentId), file);
    } on Object {
      // Read again when next opened.
      return null;
    }
    try {
      final thumb = await _client.getBinary('/api/documents/$documentId/thumb');
      await _cache.write(
        DocumentBinaryCache.thumbnailKey(documentId),
        thumb.bytes,
      );
    } on Object {
      // Read again when next shown.
    }
    return file;
  }
}
