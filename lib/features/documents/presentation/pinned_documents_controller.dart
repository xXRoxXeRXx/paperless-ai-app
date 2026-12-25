import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock/now.dart';
import '../../../core/connection/account_work.dart';
import '../../../core/connection/connection_value.dart';
import '../../../core/pinned_documents/pinned_documents_store.dart';
import '../data/documents_repository.dart';

/// Result of pinning a Document for quick access and offline reading.
enum PinOutcome { pinned, failed }

/// Owns the active Account's pinned Documents: loads them from
/// [PinnedDocumentsStore], pins a Document together with its offline file and
/// thumbnail, and unpins it.
class PinnedDocumentsController extends AsyncNotifier<List<PinnedDocument>> {
  @override
  Future<List<PinnedDocument>> build() {
    final store = ref.watch(pinnedDocumentsStoreProvider);
    return store.readAll();
  }

  /// Pins Document [documentId] and saves its file and thumbnail for offline
  /// reading. Uses [fileBytes] when already loaded; otherwise downloads them
  /// through [DocumentsRepository]. Returns [PinOutcome.failed] when the file
  /// cannot be obtained.
  Future<PinOutcome> pin(
    int documentId, {
    required String title,
    String? correspondent,
    Uint8List? fileBytes,
  }) async {
    final store = ref.read(pinnedDocumentsStoreProvider);
    final repository = ref.read(documentsRepositoryProvider);

    var resolvedFileBytes = fileBytes;
    if (resolvedFileBytes == null) {
      if (repository == null) return PinOutcome.failed;
      try {
        final file = await repository.file(documentId);
        resolvedFileBytes = file.bytes;
      } on Object {
        return PinOutcome.failed;
      }
    }

    Uint8List? thumbBytes;
    if (repository != null) {
      try {
        thumbBytes = await repository.thumbnail(documentId);
      } on Object {
        // Thumbnails are optional; the Document file is still available offline.
      }
    }

    final entry = PinnedDocument(
      documentId: documentId,
      title: title,
      correspondent: correspondent,
      pinnedAt: ref.read(nowProvider)().toUtc(),
    );

    try {
      await store.save(
        entry,
        fileBytes: resolvedFileBytes,
        thumbnailBytes: thumbBytes,
      );
    } on Object {
      return PinOutcome.failed;
    }

    await _showEntriesOf(store);
    return PinOutcome.pinned;
  }

  /// Keeps Document [documentId] pinned but deletes its offline file and
  /// thumbnail, which no longer match the Document; they are read from the
  /// Instance until it is pinned again.
  Future<void> dropOfflineCopy(int documentId) async {
    final store = ref.read(pinnedDocumentsStoreProvider);
    final entry = (await store.readAll())
        .where((p) => p.documentId == documentId)
        .firstOrNull;
    if (entry == null) return;
    await store.remove(documentId);
    await store.save(entry);
    await _showEntriesOf(store);
  }

  /// Whether [store] is still that of the active Account.
  bool _isActive(PinnedDocumentsStore store) =>
      ref.mounted && identical(ref.read(pinnedDocumentsStoreProvider), store);

  /// Shows what [store] holds now, unless the Account was switched since.
  Future<void> _showEntriesOf(PinnedDocumentsStore store) async {
    if (!_isActive(store)) return;
    final entries = await store.readAll();
    if (_isActive(store)) state = AsyncData(entries);
  }

  /// Unpins Document [documentId] and deletes its offline file and
  /// thumbnail, in the Account of [work], by default the active one.
  Future<void> unpin(int documentId, {AccountWork? work}) async {
    final started = work ?? AccountWork.start(ref);
    final accountId = started.accountId;
    if (accountId == null) return;
    final store = ref.read(pinnedDocumentsStoreForAccountProvider(accountId));
    await started.writeLocal(() => store.remove(documentId));
    if (!ref.mounted || !started.isActive) return;
    // Not [AsyncValue.value]: just after an Account switch that may still
    // be the list of the Account left.
    final current = state.currentValue;
    if (current == null) return _showEntriesOf(store);
    state = AsyncData([
      for (final existing in current)
        if (existing.documentId != documentId) existing,
    ]);
  }
}

/// The active Account's pinned Documents, most recently pinned first.
final pinnedDocumentsProvider =
    AsyncNotifierProvider<PinnedDocumentsController, List<PinnedDocument>>(
      PinnedDocumentsController.new,
    );

/// The pinned entry for Document [id], or null when it is not pinned.
final pinnedDocumentProvider = Provider.family<PinnedDocument?, int>((ref, id) {
  final pinned = ref.watch(pinnedDocumentsProvider).value;
  if (pinned == null) return null;
  for (final entry in pinned) {
    if (entry.documentId == id) return entry;
  }
  return null;
});

/// Whether Document [id] is currently pinned for the active Account.
final isDocumentPinnedProvider = Provider.family<bool, int>(
  (ref, id) => ref.watch(pinnedDocumentProvider(id)) != null,
);
