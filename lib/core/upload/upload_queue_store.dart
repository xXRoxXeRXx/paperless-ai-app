import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../background/app_locks.dart';
import '../clock/now.dart';
import '../connection/connection_controller.dart';
import '../credentials/account.dart';
import '../preferences/preference_store.dart';
import 'upload_library_store.dart';
import 'upload_staging_store.dart';

/// Persisted lifecycle state of one upload queue item.
enum PersistedUploadKind {
  waiting,
  sending,
  processing,
  stored,
  processed,
  processingFailed,
  processingSkipped,
  statusUnknown,
  duplicate,
  rejected,
  failed,
  forwarded;

  static PersistedUploadKind? tryParse(Object? raw) {
    if (raw is! String) return null;
    for (final value in values) {
      if (value.name == raw) return value;
    }
    return null;
  }
}

/// Where a queued file came from when the app found it itself: the
/// Watched Folder and the file's SHA-256, which enters the Account's
/// upload record once the Instance has it.
class UploadOrigin {
  const UploadOrigin({
    required this.folderId,
    required this.folderName,
    required this.sha256,
  });

  final String folderId;

  /// The Watched Folder's name, for display.
  final String folderName;
  final String sha256;

  Map<String, Object?> toJson() => {
    'folderId': folderId,
    'folderName': folderName,
    'sha256': sha256,
  };

  static UploadOrigin? tryParse(Object? json) => switch (json) {
    {
      'folderId': final String folderId,
      'folderName': final String folderName,
      'sha256': final String sha256,
    } =>
      UploadOrigin(folderId: folderId, folderName: folderName, sha256: sha256),
    _ => null,
  };

  @override
  bool operator ==(Object other) =>
      other is UploadOrigin &&
      other.folderId == folderId &&
      other.folderName == folderName &&
      other.sha256 == sha256;

  @override
  int get hashCode => Object.hash(folderId, folderName, sha256);
}

/// Persisted snapshot of one upload queue item across app restarts.
class PersistedUploadItem {
  const PersistedUploadItem({
    required this.id,
    required this.fileName,
    required this.kind,
    required this.createdAtMs,
    this.stagedPath,
    this.mimeType,
    this.fileLength,
    this.idempotencyKey,
    this.documentId,
    this.taskId,
    this.errorMessage,
    this.afterLostAnswer = false,
    this.afterServerError = false,
    this.origin,
    this.failedRuns = 0,
    this.library,
    this.sentToDefaultLibrary = false,
  });

  /// Stable local id, also used as the staged file name.
  final String id;
  final String fileName;
  final PersistedUploadKind kind;
  final int createdAtMs;

  /// Present only while the file is still staged on disk (`waiting`, `sending`,
  /// or retryable `failed`).
  final String? stagedPath;
  final String? mimeType;
  final int? fileLength;
  final String? idempotencyKey;
  final int? documentId;

  /// The Paperless-ngx task followed for its Processing Status; null for
  /// queues stored before it was kept.
  final String? taskId;
  final String? errorMessage;
  final bool afterLostAnswer;

  /// An earlier attempt was answered with a 5xx; false for queues stored
  /// before it was kept.
  final bool afterServerError;

  /// The Watched Folder the file came from; null for a file the user chose.
  final UploadOrigin? origin;

  /// Background runs in a row in which sending the file failed; see
  /// `UploadItem.failedRuns`.
  final int failedRuns;

  /// The upload Library chosen when the file was queued; null for the
  /// Instance's default Library.
  final UploadLibrary? library;

  /// The [library] was no longer available, so the file went to the
  /// Instance's default Library.
  final bool sentToDefaultLibrary;

  /// This item with [failedRuns] set to [count].
  PersistedUploadItem withFailedRuns(int count) => PersistedUploadItem(
    id: id,
    fileName: fileName,
    kind: kind,
    createdAtMs: createdAtMs,
    stagedPath: stagedPath,
    mimeType: mimeType,
    fileLength: fileLength,
    idempotencyKey: idempotencyKey,
    documentId: documentId,
    taskId: taskId,
    errorMessage: errorMessage,
    afterLostAnswer: afterLostAnswer,
    afterServerError: afterServerError,
    origin: origin,
    failedRuns: count,
    library: library,
    sentToDefaultLibrary: sentToDefaultLibrary,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'fileName': fileName,
    'kind': kind.name,
    'createdAtMs': createdAtMs,
    if (stagedPath != null) 'stagedPath': stagedPath,
    if (mimeType != null) 'mimeType': mimeType,
    if (fileLength != null) 'fileLength': fileLength,
    if (idempotencyKey != null) 'idempotencyKey': idempotencyKey,
    if (documentId != null) 'documentId': documentId,
    if (taskId != null) 'taskId': taskId,
    if (errorMessage != null) 'errorMessage': errorMessage,
    if (afterLostAnswer) 'afterLostAnswer': true,
    if (afterServerError) 'afterServerError': true,
    if (origin case final origin?) 'origin': origin.toJson(),
    if (failedRuns > 0) 'failedRuns': failedRuns,
    if (library case final library?) 'library': library.toJson(),
    if (sentToDefaultLibrary) 'sentToDefaultLibrary': true,
  };

  static PersistedUploadItem? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final fileName = json['fileName'];
    final kind = PersistedUploadKind.tryParse(json['kind']);
    final createdAtMs = json['createdAtMs'];
    if (id is! String ||
        fileName is! String ||
        kind == null ||
        createdAtMs is! int) {
      return null;
    }
    return PersistedUploadItem(
      id: id,
      fileName: fileName,
      kind: kind,
      createdAtMs: createdAtMs,
      stagedPath: json['stagedPath'] is String
          ? json['stagedPath'] as String
          : null,
      mimeType: json['mimeType'] is String ? json['mimeType'] as String : null,
      fileLength: json['fileLength'] is int ? json['fileLength'] as int : null,
      idempotencyKey: json['idempotencyKey'] is String
          ? json['idempotencyKey'] as String
          : null,
      documentId: json['documentId'] is int ? json['documentId'] as int : null,
      taskId: json['taskId'] is String ? json['taskId'] as String : null,
      errorMessage: json['errorMessage'] is String
          ? json['errorMessage'] as String
          : null,
      afterLostAnswer: json['afterLostAnswer'] == true,
      afterServerError: json['afterServerError'] == true,
      origin: UploadOrigin.tryParse(json['origin']),
      failedRuns: json['failedRuns'] is int ? json['failedRuns'] as int : 0,
      library: UploadLibrary.tryParse(json['library']),
      sentToDefaultLibrary: json['sentToDefaultLibrary'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PersistedUploadItem &&
      other.id == id &&
      other.fileName == fileName &&
      other.kind == kind &&
      other.createdAtMs == createdAtMs &&
      other.stagedPath == stagedPath &&
      other.mimeType == mimeType &&
      other.fileLength == fileLength &&
      other.idempotencyKey == idempotencyKey &&
      other.documentId == documentId &&
      other.taskId == taskId &&
      other.errorMessage == errorMessage &&
      other.afterLostAnswer == afterLostAnswer &&
      other.afterServerError == afterServerError &&
      other.origin == origin &&
      other.failedRuns == failedRuns &&
      other.library == library &&
      other.sentToDefaultLibrary == sentToDefaultLibrary;

  @override
  int get hashCode => Object.hash(
    id,
    fileName,
    kind,
    createdAtMs,
    stagedPath,
    mimeType,
    fileLength,
    idempotencyKey,
    documentId,
    taskId,
    errorMessage,
    afterLostAnswer,
    afterServerError,
    origin,
    failedRuns,
    library,
    sentToDefaultLibrary,
  );
}

/// Persists one Account's upload queue and lightweight status history in
/// [PreferenceStore] across app restarts.
///
/// The app and the background run both work on the queue. [merge] changes
/// only the items a writer names, under a lock [locks] hold across
/// isolates, so neither drops what the other added.
class UploadQueueStore {
  UploadQueueStore(
    this._prefs, {
    String accountId = Account.legacyId,
    AppLocks? locks,
    this._now = DateTime.now,
  }) : key = accountScoped('upload_queue', accountId),
       _locks = locks ?? InProcessAppLocks(),
       _migratesLegacy = accountId == Account.legacyId;

  /// Kept by app versions before the upload queue; only the legacy Account
  /// can have it.
  static const legacyPendingKey = 'pending_uploads';

  /// The preference key holding this Account's queue.
  final String key;

  final PreferenceStore _prefs;
  final AppLocks _locks;
  final bool _migratesLegacy;

  /// Dates migrated legacy entries, which were stored without a time.
  final DateTime Function() _now;

  /// Reads persisted items; transparently migrates legacy `pending_uploads`
  /// entries from older app versions if present.
  Future<List<PersistedUploadItem>> read() async {
    final raw = await _prefs.getString(key);
    if (raw != null) {
      return _decode(raw);
    }
    if (!_migratesLegacy) return const [];
    final legacyRaw = await _prefs.getString(legacyPendingKey);
    if (legacyRaw == null) return const [];
    final migrated = _decodeLegacy(legacyRaw);
    await _prefs.remove(legacyPendingKey);
    if (migrated.isNotEmpty) {
      await write(migrated);
    }
    return migrated;
  }

  /// Replaces the persisted queue with [items].
  Future<void> write(List<PersistedUploadItem> items) async {
    if (_migratesLegacy) await _prefs.remove(legacyPendingKey);
    if (items.isEmpty) {
      await _prefs.remove(key);
    } else {
      await _prefs.setString(
        key,
        jsonEncode([for (final item in items) item.toJson()]),
      );
    }
  }

  /// Puts [changed] in place of the stored items with the same ids (or
  /// adds them, at the end), and drops the items [removed] names; every
  /// other item stays as stored. Returns the queue as it is now.
  ///
  /// With [onlyStored], an item of [changed] that is no longer stored (the
  /// user removed it meanwhile) is not added again.
  ///
  /// [basedOn] holds items as the writer last read them: an item of
  /// [changed] named there is written only while the store still holds it
  /// so. Another writer changed it otherwise, and its change stays.
  Future<List<PersistedUploadItem>> merge({
    Iterable<PersistedUploadItem> changed = const [],
    Set<String> removed = const {},
    bool onlyStored = false,
    Map<String, PersistedUploadItem> basedOn = const {},
  }) => _locks.hold('upload-queue-$key', () async {
    final byId = {for (final item in await read()) item.id: item};
    for (final id in removed) {
      byId.remove(id);
    }
    for (final item in changed) {
      if (onlyStored && !byId.containsKey(item.id)) continue;
      if (basedOn[item.id] case final read? when byId[item.id] != read) {
        continue;
      }
      byId[item.id] = item;
    }
    final merged = byId.values.toList();
    await write(merged);
    return merged;
  });

  /// Clears all persisted upload queue data (including legacy entries).
  Future<void> clear() async {
    await _prefs.remove(key);
    if (_migratesLegacy) await _prefs.remove(legacyPendingKey);
  }

  List<PersistedUploadItem> _decode(String raw) {
    final Object? json;
    try {
      json = jsonDecode(raw);
    } on FormatException {
      return const [];
    }
    if (json is! List) return const [];
    return [for (final entry in json) ?PersistedUploadItem.tryParse(entry)];
  }

  List<PersistedUploadItem> _decodeLegacy(String raw) {
    final Object? json;
    try {
      json = jsonDecode(raw);
    } on FormatException {
      return const [];
    }
    if (json is! List) return const [];
    final now = _now().millisecondsSinceEpoch;
    final items = <PersistedUploadItem>[];
    for (var i = 0; i < json.length; i++) {
      final entry = json[i];
      if (entry case {'id': final int docId, 'name': final String name}) {
        items.add(
          PersistedUploadItem(
            id: 'legacy-$docId-$i',
            fileName: name,
            kind: PersistedUploadKind.processing,
            createdAtMs: now - i,
            documentId: docId,
          ),
        );
      }
    }
    return items;
  }
}

/// The items of the stored [queue] that hold a file from a Watched Folder,
/// so that a sync does not queue it again. One that reached the Instance
/// counts too: its hash enters the upload record only in a later step, which
/// a killed process may never take, and it must not be queued again
/// meanwhile.
///
/// Left out is a waiting or failed one without a staged copy in [staging]:
/// it was never staged, or the copy is gone. It can only be sent once a sync
/// stages the file again. One being sent always counts, as its sender may be
/// about to store that the Instance took it.
Future<List<PersistedUploadItem>> queuedWatchedItemsIn(
  UploadQueueStore queue,
  UploadStagingStore staging,
) async => (await _watchedItemsIn(queue, staging)).held;

/// The items of the stored [queue] that [queuedWatchedItemsIn] leaves out:
/// waiting or failed ones from a Watched Folder without a staged copy.
Future<List<PersistedUploadItem>> lostWatchedItemsIn(
  UploadQueueStore queue,
  UploadStagingStore staging,
) async => (await _watchedItemsIn(queue, staging)).lost;

Future<({List<PersistedUploadItem> held, List<PersistedUploadItem> lost})>
_watchedItemsIn(UploadQueueStore queue, UploadStagingStore staging) async {
  final held = <PersistedUploadItem>[];
  final lost = <PersistedUploadItem>[];
  for (final item in await queue.read()) {
    if (item.origin == null) continue;
    final needsCopy =
        item.kind == PersistedUploadKind.waiting ||
        item.kind == PersistedUploadKind.failed;
    final path = item.stagedPath;
    final hasCopy = path != null && await staging.exists(path);
    (needsCopy && !hasCopy ? lost : held).add(item);
  }
  if (lost.isEmpty) return (held: held, lost: lost);
  // A sender deletes the copy after it stored the outcome: an item that
  // changed since it was read was just sent.
  final now = {for (final item in await queue.read()) item.id: item};
  return (
    held: [
      ...held,
      for (final item in lost)
        if (now[item.id] != item) item,
    ],
    lost: [
      for (final item in lost)
        if (now[item.id] == item) item,
    ],
  );
}

/// The lock held while sending the queue of the Account [accountId]: by the
/// app, or by the background run of Watched Folders, never by both.
String uploadSendLock(String accountId) =>
    accountScoped('upload-send', accountId);

/// The upload queue store of the Account with the given id, backed by
/// [preferenceStoreProvider].
final uploadQueueStoreForAccountProvider =
    Provider.family<UploadQueueStore, String>(
      (ref, accountId) => UploadQueueStore(
        ref.watch(preferenceStoreProvider),
        accountId: accountId,
        locks: ref.watch(appLocksProvider),
        now: ref.watch(nowProvider),
      ),
    );

/// The upload queue store of the active Account.
final uploadQueueStoreProvider = Provider<UploadQueueStore>(
  (ref) => ref.watch(
    uploadQueueStoreForAccountProvider(ref.watch(activeAccountIdProvider)),
  ),
);
