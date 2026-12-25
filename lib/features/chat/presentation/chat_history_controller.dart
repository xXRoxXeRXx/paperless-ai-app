import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/chat_history/chat_history_store.dart';
import '../../../core/connection/account_work.dart';
import '../../../core/connection/connection_controller.dart';
import '../data/saved_chat.dart';

export '../../../core/chat_history/chat_history_store.dart'
    show chatHistoryStoreProvider;
export '../data/saved_chat.dart';

/// The past chats kept on the device, most recent first. Lets the user
/// delete one or all of them. Disconnecting deletes them all (see
/// [ConnectionController.disconnect]).
class ChatHistoryController extends AsyncNotifier<List<SavedChat>> {
  @override
  Future<List<SavedChat>> build() async {
    // Reloads on every connection change, so a disconnect empties it.
    if (ref.watch(connectedCredentialsProvider) == null) return const [];
    final records = await ref.watch(chatHistoryStoreProvider).readAll();
    return _sorted([for (final r in records) ?SavedChat.decode(r)]);
  }

  /// Keeps [chat], replacing the earlier state of the same conversation.
  Future<void> save(SavedChat chat) => _serially(_save(chat));

  /// Deletes [chat] from the device and returns its Undo, which brings it
  /// back into the history of the Account it was deleted from. The Undo does
  /// nothing once another Account is connected.
  Future<Future<void> Function()> deleteWithUndo(SavedChat chat) async {
    final work = AccountWork.start(ref);
    await delete(chat.key, work: work);
    return () => _serially(_save(chat), work: work);
  }

  _Change _save(SavedChat chat) => (store, work, current) async {
    final chats = await future;
    if (!current()) return;
    await work.writeLocal(() => store.write(chat.key.id, chat.encode()));
    if (!current()) return;
    state = AsyncData(
      _sorted([chat, ...chats.where((c) => c.key != chat.key)]),
    );
  };

  /// Deletes the conversation with [key] from the device, in the Account of
  /// [work], by default the active one. Unlike the other changes it is not
  /// dropped after an Account switch: that Account loses the chat all the
  /// same, only the list shown stays. Runs after the earlier changes, so an
  /// in-flight [save] cannot briefly restore a deleted chat.
  Future<void> delete(ChatKey key, {AccountWork? work}) {
    final started = work ?? AccountWork.start(ref);
    final accountId = started.accountId;
    if (accountId == null) return Future.value();
    final store = ref.read(chatHistoryStoreForAccountProvider(accountId));
    bool current() => ref.mounted && started.isActive;
    Future<void> hide() async {
      if (!current()) return;
      final chats = await future;
      if (current() && chats.any((c) => c.key == key)) {
        state = AsyncData([...chats.where((c) => c.key != key)]);
      }
    }

    return _after(() async {
      await hide();
      await started.writeLocal(() => store.delete(key.id));
      // The user may have come back to the Account before it was deleted,
      // so the list was loaded with it.
      await hide();
    });
  }

  /// Deletes every conversation from the device.
  Future<void> deleteAll() => _serially((store, work, current) async {
    await future;
    if (!current()) return;
    await work.writeLocal(store.clear);
    if (!current()) return;
    state = const AsyncData([]);
  });

  /// The last change, which the next one waits for.
  Future<void> _changes = Future.value();

  /// Runs [change] after the earlier ones, so each one reads the list the
  /// one before left and none is lost.
  Future<void> _after(Future<void> Function() change) {
    final next = _changes.then((_) => change());
    _changes = next.then<void>((_) {}, onError: (_) {});
    return next;
  }

  /// Runs [change] through [_after], in the Account of [work], by default
  /// the active one.
  ///
  /// The change is dropped once that Account is no longer the active one: a
  /// change asked for just before an Account switch or a disconnect never
  /// writes into another Account's history or brings back a cleared one.
  /// [change] checks `current()` again after each await.
  Future<void> _serially(_Change change, {AccountWork? work}) {
    if (!ref.mounted) return Future.value();
    final started = work ?? AccountWork.start(ref);
    final accountId = started.accountId;
    if (accountId == null) return Future.value();
    final store = ref.read(chatHistoryStoreForAccountProvider(accountId));
    bool current() => ref.mounted && started.isActive;
    return _after(() async {
      if (current()) await change(store, started, current);
    });
  }

  static List<SavedChat> _sorted(List<SavedChat> chats) =>
      chats..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
}

/// One change to the chat history: given the store it writes to, the work
/// it writes through and whether its Account is still the active one.
typedef _Change = Future<void> Function(
  ChatHistoryStore store,
  AccountWork work,
  bool Function() current,
);

/// The past chats kept on the device, most recent first.
final chatHistoryProvider =
    AsyncNotifierProvider<ChatHistoryController, List<SavedChat>>(
      ChatHistoryController.new,
    );
