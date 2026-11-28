import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/chat_history/chat_history_store.dart';
import '../../../core/connection/connection_controller.dart';
import '../data/saved_chat.dart';

export '../../../core/chat_history/chat_history_store.dart'
    show chatHistoryStoreProvider;
export '../data/saved_chat.dart';

/// The past chats kept on the device, most recent first. Lets the user
/// delete one or all of them. Disconnecting deletes them all (see
/// [ConnectionController.disconnect]).
class ChatHistoryController extends AsyncNotifier<List<SavedChat>> {
  ChatHistoryStore get _store => ref.read(chatHistoryStoreProvider);

  @override
  Future<List<SavedChat>> build() async {
    // Reloads on every connection change, so a disconnect empties it.
    if (ref.watch(instanceClientProvider) == null) return const [];
    final records = await ref.watch(chatHistoryStoreProvider).readAll();
    return _sorted([for (final r in records) ?SavedChat.decode(r)]);
  }

  /// Keeps [chat], replacing the earlier state of the same conversation;
  /// also brings back a conversation just deleted.
  Future<void> save(SavedChat chat) => _serially(() async {
    final chats = await future;
    await _store.write(chat.key.id, chat.encode());
    state = AsyncData(
      _sorted([chat, ...chats.where((c) => c.key != chat.key)]),
    );
  });

  /// Deletes the conversation with [key] from the device. It leaves the
  /// list at once, so a row swiped away does not linger while the device
  /// catches up.
  Future<void> delete(ChatKey key) {
    if (state.value case final chats?) {
      state = AsyncData([...chats.where((c) => c.key != key)]);
    }
    return _deleteStored(key);
  }

  Future<void> _deleteStored(ChatKey key) => _serially(() async {
    final chats = await future;
    await _store.delete(key.id);
    state = AsyncData([...chats.where((c) => c.key != key)]);
  });

  /// Deletes every conversation from the device.
  Future<void> deleteAll() => _serially(() async {
    await future;
    await _store.clear();
    state = const AsyncData([]);
  });

  /// The last change, which the next one waits for.
  Future<void> _changes = Future.value();

  /// Runs [change] after the earlier ones, so each one reads the list the
  /// one before left and none is lost.
  Future<void> _serially(Future<void> Function() change) {
    final next = _changes.then((_) => change());
    _changes = next.then<void>((_) {}, onError: (_) {});
    return next;
  }

  static List<SavedChat> _sorted(List<SavedChat> chats) =>
      chats..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
}

/// The past chats kept on the device, most recent first.
final chatHistoryProvider =
    AsyncNotifierProvider<ChatHistoryController, List<SavedChat>>(
      ChatHistoryController.new,
    );
