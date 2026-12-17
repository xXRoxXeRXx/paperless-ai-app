import 'dart:convert';

import 'package:paperless_ai/core/upload/watched_folder_store.dart';

/// In-memory [WatchedFolderStore] that keeps its state as the JSON the
/// device stores, so every update goes through the same encoding.
class FakeWatchedFolderStore implements WatchedFolderStore {
  String? raw;

  /// When set, [update] throws it, as a store that cannot be written does.
  Object? updateError;

  WatchedFolderState get state => WatchedFolderState.parse(raw);

  @override
  Future<WatchedFolderState> read() async => state;

  @override
  Future<WatchedFolderState> update(
    WatchedFolderState Function(WatchedFolderState state) change,
  ) async {
    if (updateError case final error?) throw error;
    final next = change(state);
    raw = jsonEncode(next.toJson());
    return next;
  }

  @override
  Future<void> clear() async => raw = null;
}
