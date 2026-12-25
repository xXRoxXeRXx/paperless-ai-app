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
    final target = _target();
    await delete(chat.key);
    if (target == null) return () async {};
    return () => _serially(_save(chat), target: target);
  }

  _Change _save(SavedChat chat) => (store, current) async {
    final chats = await future;
    if (!current()) return;
    await store.write(chat.key.id, chat.encode());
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
    return _after(() async {
      if (current()) {
        final chats = await future;
        if (current()) {
          state = AsyncData([...chats.where((c) => c.key != key)]);
        }
      }
      await started.writeLocal(() => store.delete(key.id));
    });
  }

  /// Deletes every conversation from the device.
  Future<void> deleteAll() => _serially((store, current) async {
    await future;
    if (!current()) return;
    await store.clear();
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

  /// Runs [change] through [_after].
  ///
  /// The change gets the store of [target], by default the Account connected
  /// when it was asked for, and is dropped once that Account is no longer
  /// the connected one: a change asked for just before an Account switch or
  /// a disconnect never writes into another Account's history or brings
  /// back a cleared one. [change] checks `current()` again after each await.
  Future<void> _serially(_Change change, {_Target? target}) {
    final bound = target ?? _target();
    if (bound == null) return Future.value();
    bool current() => ref.mounted && _connectedAccountId() == bound.accountId;
    return _after(() async {
      if (current()) await change(bound.store, current);
    });
  }

  /// The connected Account and its store, or null while disconnected.
  _Target? _target() {
    if (!ref.mounted) return null;
    final accountId = _connectedAccountId();
    if (accountId == null) return null;
    return (accountId: accountId, store: ref.read(chatHistoryStoreProvider));
  }

  String? _connectedAccountId() =>
      switch (ref.read(connectionControllerProvider).value) {
        Connected(:final account) => account.id,
        _ => null,
      };

  static List<SavedChat> _sorted(List<SavedChat> chats) =>
      chats..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
}

/// One change to the chat history: given the store it writes to and
/// whether its Account is still the connected one.
typedef _Change = Future<void> Function(
  ChatHistoryStore store,
  bool Function() current,
);

/// The Account a change belongs to, and that Account's store.
typedef _Target = ({String accountId, ChatHistoryStore store});

/// The past chats kept on the device, most recent first.
final chatHistoryProvider =
    AsyncNotifierProvider<ChatHistoryController, List<SavedChat>>(
      ChatHistoryController.new,
    );
