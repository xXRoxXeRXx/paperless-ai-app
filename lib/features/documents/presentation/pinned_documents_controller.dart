import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock/now.dart';
import '../../../core/connection/account_work.dart';
import '../../../core/pinned_documents/pinned_documents_store.dart';
import '../data/documents_repository.dart';

/// Result of pinning a Document for quick access and offline reading.
/// [cutOff]: the user left the Account before the file was there, so nothing
/// was pinned; not a failure to report.
enum PinOutcome { pinned, failed, cutOff }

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
  ///
  /// The pin belongs to the Account it was asked for in, also when another
  /// one is active by the time the file is here. Nothing is saved once that
  /// Account is signed out.
  Future<PinOutcome> pin(
    int documentId, {
    required String title,
    String? correspondent,
    Uint8List? fileBytes,
  }) async {
    final work = AccountWork.start(ref);
    final store = work.read(pinnedDocumentsStoreProvider);
    final repository = work.read(documentsRepositoryProvider);
    if (repository == null) return PinOutcome.failed;

    final Uint8List file;
    try {
      file =
          fileBytes ??
          (await work.send(() => repository.file(documentId))).bytes;
    } on AccountChanged {
      return PinOutcome.cutOff;
    } on Object {
      return PinOutcome.failed;
    }

    Uint8List? thumbBytes;
    try {
      thumbBytes = await work.send(() => repository.thumbnail(documentId));
    } on Object {
      // Thumbnails are optional; the Document file is still available offline.
    }

    final entry = PinnedDocument(
      documentId: documentId,
      title: title,
      correspondent: correspondent,
      pinnedAt: ref.read(nowProvider)().toUtc(),
    );

    try {
      final saved = await work.writeLocal(
        () => store.save(entry, fileBytes: file, thumbnailBytes: thumbBytes),
      );
      if (!saved) return PinOutcome.cutOff;
    } on Object {
      return PinOutcome.failed;
    }

    await _showEntriesOf(store, work);
    return PinOutcome.pinned;
  }

  /// Keeps Document [documentId] pinned but deletes its offline file and
  /// thumbnail, which no longer match the Document; they are read from the
  /// Instance until it is pinned again.
  Future<void> dropOfflineCopy(int documentId) async {
    final work = AccountWork.start(ref);
    final store = work.read(pinnedDocumentsStoreProvider);
    await _replaceOfflineFile(store, work, documentId, null);
    await _showEntriesOf(store, work);
  }

  /// Makes [file], just read from the Instance, the offline file of the
  /// pinned Document [documentId], with its new thumbnail or, when that
  /// cannot be read, none. The pin keeps its place in the list: the user did
  /// not pin the Document again. Does nothing when it is not pinned.
  Future<void> replaceOfflineCopy(int documentId, Uint8List file) async {
    final work = AccountWork.start(ref);
    final store = work.read(pinnedDocumentsStoreProvider);
    final repository = work.read(documentsRepositoryProvider);
    // The old thumbnail goes first: the repository would answer with it.
    await _replaceOfflineFile(store, work, documentId, file);
    try {
      final thumbnail = await work.send(
        () async => repository?.thumbnail(documentId),
      );
      if (thumbnail != null) {
        await work.writeLocal(() async {
          // Unpinned meanwhile?
          final entry = await _entryOf(store, documentId);
          if (entry != null) {
            await store.save(entry, thumbnailBytes: thumbnail);
          }
        });
      }
    } on Object {
      // Thumbnails are optional.
    }
    await _showEntriesOf(store, work);
  }

  Future<void> _replaceOfflineFile(
    PinnedDocumentsStore store,
    AccountWork work,
    int documentId,
    Uint8List? file,
  ) => work.writeLocal(() async {
    final entry = await _entryOf(store, documentId);
    if (entry == null) return;
    await store.remove(documentId);
    await store.save(entry);
    if (file == null) return;
    try {
      await store.save(entry, fileBytes: file);
    } on Object {
      // Still pinned, but without an offline file, as after dropping it.
    }
  });

  static Future<PinnedDocument?> _entryOf(
    PinnedDocumentsStore store,
    int documentId,
  ) async => (await store.readAll())
      .where((p) => p.documentId == documentId)
      .firstOrNull;

  /// Shows what [store], that of the Account of [work], holds now, unless
  /// another Account is active.
  Future<void> _showEntriesOf(
    PinnedDocumentsStore store,
    AccountWork work,
  ) async {
    if (!ref.mounted || !work.isActive) return;
    final entries = await store.readAll();
    if (ref.mounted && work.isActive) state = AsyncData(entries);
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
    final List<PinnedDocument> entries;
    try {
      // Not [AsyncValue.value]: just after an Account switch that may still
      // be the list of the Account left.
      entries = await future;
    } on Object {
      return;
    }
    if (!ref.mounted || !started.isActive) return;
    state = AsyncData([
      for (final existing in entries)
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
