import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/cache/app_cache.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/cursor_page.dart';
import '../../../core/instance/instance_client.dart';
import '../../../core/instance/instance_connection.dart';
import '../../../core/pinned_documents/pinned_documents_store.dart';
import 'document.dart';
import 'document_detail.dart';
import 'document_facets.dart';
import 'document_file.dart';
import 'document_metadata.dart';
import 'document_query.dart';
import 'document_update.dart';
import 'paperless_ai/paperless_ai_documents_repository.dart';
import 'paperless_ngx/paperless_ngx_documents_repository.dart';
import 'saved_view.dart';

/// Reads and changes the Documents of the Instance: list pages, details,
/// metadata names, counts, files and thumbnails. One implementation per
/// Instance Type; files and thumbnails are kept in the [AppCache].
abstract interface class DocumentsRepository {
  /// How many Documents one list page holds, unless a caller asks for
  /// another number.
  static const pageSize = 25;

  /// The most Documents one ZIP download may hold, as the Instance
  /// allows; null when it sets no limit.
  int? get maxZipDocuments;

  /// One page of the Documents [query] matches. Pass the previous page's
  /// [CursorPage.nextCursor] as [cursor] with the same [query].
  Future<CursorPage<DocumentRow>> fetchPage(
    DocumentQuery query, {
    String? cursor,
    int limit = pageSize,
  });

  /// One page of the Documents a Saved View shows, filtered and sorted as
  /// its [query] says; the app's own [DocumentQuery] plays no part. Pass
  /// the previous page's [CursorPage.nextCursor] as [cursor] with the same
  /// [query].
  Future<CursorPage<DocumentRow>> fetchSavedViewPage(
    SavedViewQuery query, {
    String? cursor,
    int limit = pageSize,
  });

  /// The Saved Views the Instance has for the user: their own and those
  /// shared with them, in the Instance's order. Empty when the user may
  /// not read any.
  Future<List<SavedView>> fetchSavedViews();

  /// Saves [draft] as a Saved View of the user on the Instance; returns
  /// it as the Instance stored it.
  Future<SavedView> createSavedView(SavedViewDraft draft);

  /// Renames Saved View [id].
  Future<void> renameSavedView(int id, String name);

  /// Deletes Saved View [id].
  Future<void> deleteSavedView(int id);

  /// The names of tags, correspondents and document types, and the Custom
  /// Field definitions.
  Future<DocumentMetadata> fetchMetadata();

  /// The counts behind the filter options for the Documents [query]
  /// matches. Sort does not matter there.
  Future<DocumentFacets> fetchFacets(DocumentQuery query);

  /// How many Documents [query] matches, without the counts behind the
  /// filter options and without reading the names, for a counter such as
  /// those on the Overview. Sort does not matter there.
  Future<DocumentCount> countDocuments(DocumentQuery query);

  /// The metadata of one Document.
  Future<DocumentDetail> fetchDocument(int id);

  /// Changes the metadata of one Document and returns it as the Instance
  /// stored it, with what the Instance noted about the change.
  Future<DocumentUpdateResult> updateDocument(int id, DocumentUpdate update);

  /// Applies [edit] to every Document in [ids]; the result names those
  /// that failed.
  Future<DocumentBulkEditResult> bulkEdit(List<int> ids, DocumentBulkEdit edit);

  /// Deletes one Document on the Instance and removes its cached file and
  /// thumbnail from the device.
  Future<void> deleteDocument(int id);

  /// Streams a ZIP archive of the original files of [ids] into [target].
  Future<InstanceDownloadedFile> downloadZip(
    List<int> ids, {
    required File target,
    InstanceCancelToken? cancelToken,
    void Function(int received, int total)? onProgress,
  });

  /// The file of Document [id], from the [AppCache] or offline pinned store
  /// when available, otherwise from the Instance (and then cached, so
  /// reopening is instant).
  Future<DocumentFile> file(int id);

  /// The thumbnail of Document [id], from the [AppCache] or offline pinned
  /// store when available, otherwise from the Instance (and then cached).
  Future<Uint8List> thumbnail(int id);
}

/// How many Documents a query matches.
@immutable
class DocumentCount {
  const DocumentCount(this.total, {this.approximate = false});

  /// Null when the Instance gave no count.
  final int? total;

  /// True when [total] is rough, such as in Companion Mode over a size.
  final bool approximate;

  @override
  bool operator ==(Object other) =>
      other is DocumentCount &&
      other.total == total &&
      other.approximate == approximate;

  @override
  int get hashCode => Object.hash(total, approximate);
}

/// The repository for the current connection, for the active Account's
/// Instance Type; null while disconnected.
final documentsRepositoryProvider = Provider<DocumentsRepository?>((ref) {
  final cache = ref.watch(appCacheProvider);
  final pinned = ref.watch(pinnedDocumentsStoreProvider);
  return switch (ref.watch(instanceConnectionProvider)) {
    final connection? => documentsRepositoryFor(
      connection,
      cache: cache,
      pinned: pinned,
    ),
    null => null,
  };
});

/// The [DocumentsRepository] for the Instance Type of [connection], of any
/// Account, with that Account's [cache] and [pinned] Documents.
DocumentsRepository documentsRepositoryFor(
  InstanceConnection connection, {
  required AppCache cache,
  required PinnedDocumentsStore pinned,
}) => switch (connection) {
  PaperlessAiConnection(:final client) => PaperlessAiDocumentsRepository(
    client: client,
    cache: cache,
    pinnedDocuments: pinned,
  ),
  PaperlessNgxConnection(:final client) => PaperlessNgxDocumentsRepository(
    client: client,
    cache: cache,
    pinnedDocuments: pinned,
  ),
};
