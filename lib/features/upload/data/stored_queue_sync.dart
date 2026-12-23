import '../../../core/upload/upload_queue_store.dart';
import '../../../core/upload/upload_staging_store.dart';
import 'upload_item.dart';
import 'upload_item_codec.dart';

/// Keeps the upload queue the app holds and the stored one in step, for one
/// connection.
///
/// The background run of Watched Folders changes the stored queue too. So
/// this writes only the items the app changed ([UploadQueueStore.merge]),
/// and hands over what the background run changed ([onTaken]).
class StoredQueueSync {
  StoredQueueSync({
    required this._store,
    required this._staging,
    required this.isCurrent,
    required this.items,
    required this.isSending,
    required this.onTaken,
    required this.onSaveFailed,
  });

  final UploadQueueStore _store;
  final UploadStagingStore _staging;

  /// Whether the connection this was made for still is the current one;
  /// once it is not, nothing is read into the queue or written any more.
  final bool Function() isCurrent;

  /// The queue as the app holds it now.
  final List<UploadItem> Function() items;

  /// Whether the app is sending the item with this id itself: what is
  /// stored for it is then not taken in.
  final bool Function(String id) isSending;

  /// Puts the items taken in from the store into the queue. It must do so
  /// before it returns: a save in between would take them for removed.
  final void Function(List<UploadItem> taken) onTaken;

  /// Told why the queue could not be saved; it is saved with the next
  /// change.
  final void Function(Object error) onSaveFailed;

  /// Each item as last written or taken in.
  Map<String, PersistedUploadItem> _written = const {};

  /// Each item as last read from the store; a stored item that differs was
  /// changed by the background run.
  Map<String, PersistedUploadItem> _seen = const {};
  Future<void> _restored = Future.value();
  Future<void> _saving = Future.value();

  /// Completes once the queue kept from the last start is restored, at once
  /// when [restore] was not called.
  Future<void> get restored => _restored;

  /// Takes in the queue kept from the last start. Saving waits for it.
  Future<void> restore() => _restored = takeInStored();

  /// Takes in every stored item that was changed since it was last read.
  Future<void> takeInStored() async {
    final stored = await _store.read();
    if (!isCurrent()) return;
    await _takeIn(stored);
  }

  Future<void> _takeIn(List<PersistedUploadItem> stored) async {
    final taken = <UploadItem>[];
    for (final entry in stored) {
      if (_seen[entry.id] == entry) continue;
      _seen = {..._seen, entry.id: entry};
      if (_written[entry.id] == entry) continue;
      if (isSending(entry.id)) continue;
      final path = entry.stagedPath;
      final stagedExists = path != null && await _staging.exists(path);
      if (!isCurrent()) return;
      taken.add(
        restoreUploadItem(entry, staging: _staging, stagedExists: stagedExists),
      );
    }
    if (taken.isEmpty) return;
    _written = {
      ..._written,
      for (final item in taken) item.id: persistUploadItem(item),
    };
    onTaken(taken);
  }

  /// Writes what changed in the queue since the last save.
  ///
  /// One write at a time: each is based on what the one before stored.
  Future<void> save() {
    final write = _saving.then((_) => _saveNow());
    _saving = write.catchError((Object _) {});
    return write;
  }

  Future<void> _saveNow() async {
    await _restored;
    if (!isCurrent()) return;
    final snapshot = {
      for (final item in items()) item.id: persistUploadItem(item),
    };
    final written = _written;
    final changed = [
      for (final MapEntry(key: id, value: item) in snapshot.entries)
        if (written[id] != item) item,
    ];
    final removed = {
      for (final id in written.keys)
        if (!snapshot.containsKey(id)) id,
    };
    if (changed.isEmpty && removed.isEmpty) return;
    _written = snapshot;
    try {
      // An item the background run changed since it was last read keeps
      // that change; [_takeIn] takes it in.
      final stored = await _store.merge(
        changed: changed,
        removed: removed,
        basedOn: _seen,
      );
      if (!isCurrent()) return;
      final storedById = {for (final item in stored) item.id: item};
      _seen = {
        ..._seen,
        for (final item in changed)
          if (storedById[item.id] == item) item.id: item,
      }..removeWhere((id, _) => removed.contains(id));
      await _takeIn(stored);
    } on Object catch (error) {
      // Written again with the next change.
      _written = written;
      onSaveFailed(error);
    }
  }
}
