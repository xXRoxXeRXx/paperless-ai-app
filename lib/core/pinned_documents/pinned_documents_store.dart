import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../connection/connection_controller.dart';
import '../credentials/account.dart';
import '../storage/backup_exclusion.dart';
import '../storage/serial_queue.dart';

/// Orders pinned Documents most recently pinned first, breaking ties by id.
int comparePinnedDocuments(PinnedDocument a, PinnedDocument b) {
  final byDate = b.pinnedAt.compareTo(a.pinnedAt);
  return byDate != 0 ? byDate : b.documentId.compareTo(a.documentId);
}

/// A Document pinned by the user for quick access on the Overview and kept
/// available offline on this device.
class PinnedDocument {
  const PinnedDocument({
    required this.documentId,
    required this.title,
    required this.pinnedAt,
    this.correspondent,
  });

  final int documentId;
  final String title;
  final DateTime pinnedAt;
  final String? correspondent;

  Map<String, Object?> toJson() => {
    'documentId': documentId,
    'title': title,
    'pinnedAt': pinnedAt.toUtc().toIso8601String(),
    if (correspondent != null) 'correspondent': correspondent,
  };

  static PinnedDocument? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['documentId'];
    final title = json['title'];
    final pinnedAtRaw = json['pinnedAt'];
    if (id is! int || title is! String || pinnedAtRaw is! String) return null;
    final pinnedAt = DateTime.tryParse(pinnedAtRaw);
    if (pinnedAt == null) return null;
    return PinnedDocument(
      documentId: id,
      title: title,
      pinnedAt: pinnedAt.toUtc(),
      correspondent: json['correspondent'] is String
          ? json['correspondent'] as String
          : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PinnedDocument &&
      other.documentId == documentId &&
      other.title == title &&
      other.pinnedAt.toUtc() == pinnedAt.toUtc() &&
      other.correspondent == correspondent;

  @override
  int get hashCode =>
      Object.hash(documentId, title, pinnedAt.toUtc(), correspondent);
}

/// Where one Account's pinned Documents and their offline files and thumbnails
/// are kept on the device (device seam).
///
/// Signing out of the Account calls [clear], so nothing outlives it.
abstract interface class PinnedDocumentsStore {
  /// Every pinned Document, most recently pinned first.
  Future<List<PinnedDocument>> readAll();

  /// The offline file bytes of pinned Document [documentId], or null when none
  /// are stored.
  Future<Uint8List?> readFile(int documentId);

  /// The offline thumbnail bytes of pinned Document [documentId], or null when
  /// none are stored.
  Future<Uint8List?> readThumbnail(int documentId);

  /// Stores [entry] (and optionally its [fileBytes] and [thumbnailBytes]).
  /// Omitting [fileBytes] or [thumbnailBytes] preserves any bytes already on
  /// disk for [entry.documentId].
  Future<void> save(
    PinnedDocument entry, {
    Uint8List? fileBytes,
    Uint8List? thumbnailBytes,
  });

  /// Deletes the pinned Document [documentId] together with its offline file
  /// and thumbnail; nothing happens when it is not pinned.
  Future<void> remove(int documentId);

  /// Deletes every pinned Document and offline file for this Account.
  Future<void> clear();
}

/// Keeps one Account's pinned Documents in the app's support directory.
/// Unlike the cache directory, the system never evicts it, and an uninstall
/// deletes it on both platforms. The directory is kept out of device backups.
class FilePinnedDocumentsStore implements PinnedDocumentsStore {
  FilePinnedDocumentsStore({
    Future<Directory> Function()? directory,
    Future<void> Function(Directory directory)? excludeFromBackup,
  }) : _directory =
           directory ?? (() => pinnedDocumentsDirectory(Account.legacyId)),
       _excludeFromBackup = excludeFromBackup ?? excludeDirectoryFromBackup;

  final Future<Directory> Function() _directory;
  final Future<void> Function(Directory directory) _excludeFromBackup;
  final _queue = SerialQueue();

  Future<File> _metaFile(int id) async =>
      File('${(await _directory()).path}${Platform.pathSeparator}doc_$id.json');

  Future<File> _binaryFile(int id) async =>
      File('${(await _directory()).path}${Platform.pathSeparator}doc_$id.bin');

  Future<File> _thumbFile(int id) async => File(
    '${(await _directory()).path}${Platform.pathSeparator}doc_$id.thumb',
  );

  Future<void> _writeAtomic(File target, List<int> bytes) async {
    final pending = File('${target.path}.tmp');
    await pending.writeAsBytes(bytes, flush: true);
    await pending.rename(target.path);
  }

  Future<Uint8List?> _readBytes(File file) async {
    try {
      return await file.readAsBytes();
    } on FileSystemException {
      return null;
    }
  }

  @override
  Future<List<PinnedDocument>> readAll() => _queue.run(() async {
    final directory = await _directory();
    if (!await directory.exists()) return const [];
    final entries = <PinnedDocument>[];
    await for (final entity in directory.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      try {
        final raw = await entity.readAsString();
        final entry = PinnedDocument.tryParse(jsonDecode(raw));
        if (entry != null) entries.add(entry);
      } on Object {
        // Ignore unreadable or corrupted entries rather than failing the list.
      }
    }
    entries.sort(comparePinnedDocuments);
    return entries;
  });

  @override
  Future<Uint8List?> readFile(int documentId) => _queue.run(() async {
    return _readBytes(await _binaryFile(documentId));
  });

  @override
  Future<Uint8List?> readThumbnail(int documentId) => _queue.run(() async {
    return _readBytes(await _thumbFile(documentId));
  });

  @override
  Future<void> save(
    PinnedDocument entry, {
    Uint8List? fileBytes,
    Uint8List? thumbnailBytes,
  }) => _queue.run(() async {
    final meta = await _metaFile(entry.documentId);
    await meta.parent.create(recursive: true);
    await _excludeFromBackup(meta.parent);
    if (fileBytes != null) {
      await _writeAtomic(await _binaryFile(entry.documentId), fileBytes);
    }
    if (thumbnailBytes != null) {
      await _writeAtomic(await _thumbFile(entry.documentId), thumbnailBytes);
    }
    await _writeAtomic(meta, utf8.encode(jsonEncode(entry.toJson())));
  });

  @override
  Future<void> remove(int documentId) => _queue.run(() async {
    for (final file in [
      await _metaFile(documentId),
      await _binaryFile(documentId),
      await _thumbFile(documentId),
    ]) {
      if (await file.exists()) await file.delete();
    }
  });

  @override
  Future<void> clear() => _queue.run(() async {
    final directory = await _directory();
    if (await directory.exists()) await directory.delete(recursive: true);
  });
}

/// The directory that holds the pinned Documents of the Account [accountId].
Future<Directory> pinnedDocumentsDirectory(String accountId) async {
  final base = await getApplicationSupportDirectory();
  final name = accountScoped('pinned_documents', accountId);
  return Directory('${base.path}${Platform.pathSeparator}$name');
}

/// The pinned Documents store of the Account with the given id. Tests override
/// it with a fake.
final pinnedDocumentsStoreForAccountProvider =
    Provider.family<PinnedDocumentsStore, String>(
      (ref, accountId) => FilePinnedDocumentsStore(
        directory: () => pinnedDocumentsDirectory(accountId),
      ),
    );

/// The pinned Documents store of the active Account.
final pinnedDocumentsStoreProvider = Provider<PinnedDocumentsStore>(
  (ref) => ref.watch(
    pinnedDocumentsStoreForAccountProvider(ref.watch(activeAccountIdProvider)),
  ),
);
