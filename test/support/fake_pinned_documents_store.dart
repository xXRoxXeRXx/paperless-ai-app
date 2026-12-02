import 'dart:typed_data';

import 'package:paperless_ai/core/pinned_documents/pinned_documents_store.dart';

/// In-memory [PinnedDocumentsStore] for tests.
class FakePinnedDocumentsStore implements PinnedDocumentsStore {
  final Map<int, PinnedDocument> entries = {};
  final Map<int, Uint8List> files = {};
  final Map<int, Uint8List> thumbnails = {};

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
    entries[entry.documentId] = entry;
    if (fileBytes != null) files[entry.documentId] = fileBytes;
    if (thumbnailBytes != null) thumbnails[entry.documentId] = thumbnailBytes;
  }

  @override
  Future<void> remove(int documentId) async {
    entries.remove(documentId);
    files.remove(documentId);
    thumbnails.remove(documentId);
  }

  @override
  Future<void> clear() async {
    entries.clear();
    files.clear();
    thumbnails.clear();
  }
}
