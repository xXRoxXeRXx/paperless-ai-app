import 'dart:typed_data';

import 'package:paperless_ai/core/pinned_documents/pinned_documents_store.dart';

/// In-memory [PinnedDocumentsStore] for tests.
class FakePinnedDocumentsStore implements PinnedDocumentsStore {
  final Map<int, PinnedDocument> entries = {};
  final Map<int, Uint8List> files = {};
  final Map<int, Uint8List> thumbnails = {};

  /// Thrown by every change while set, as when the storage cannot be written.
  Object? writeError;

  void _checkWritable() {
    if (writeError case final error?) throw error;
  }

  @override
  Future<List<PinnedDocument>> readAll() async =>
      entries.values.toList()..sort(comparePinnedDocuments);

  @override
  Future<Uint8List?> readFile(int documentId) async => files[documentId];

  @override
  Future<Uint8List?> readThumbnail(int documentId) async =>
      thumbnails[documentId];

  @override
  Future<void> save(
    PinnedDocument entry, {
    Uint8List? fileBytes,
    Uint8List? thumbnailBytes,
  }) async {
    _checkWritable();
    entries[entry.documentId] = entry;
    if (fileBytes != null) files[entry.documentId] = fileBytes;
    if (thumbnailBytes != null) thumbnails[entry.documentId] = thumbnailBytes;
  }

  @override
  Future<void> remove(int documentId) async {
    _checkWritable();
    entries.remove(documentId);
    files.remove(documentId);
    thumbnails.remove(documentId);
  }

  @override
  Future<void> clear() async {
    _checkWritable();
    entries.clear();
    files.clear();
    thumbnails.clear();
  }
}
