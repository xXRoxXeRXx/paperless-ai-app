import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../connection/connection_controller.dart';
import '../credentials/account.dart';
import '../storage/backup_exclusion.dart';

export '../storage/backup_exclusion.dart' show excludeDirectoryFromBackup;

/// Where one Account's past Archive Chats and Document Chats are kept
/// (device seam).
///
/// Conversations stay on the device only; nothing is sent to the Instance
/// beyond the earlier turns of the conversation being continued. Each
/// conversation is one opaque record under its id; the app decides what a
/// record holds.
abstract interface class ChatHistoryStore {
  /// Every stored record, in no particular order.
  Future<List<String>> readAll();

  /// Stores [record] under [id], replacing an earlier one. [id] contains
  /// only letters, digits and dashes.
  Future<void> write(String id, String record);

  /// Deletes the record with [id]; nothing happens when there is none.
  Future<void> delete(String id);

  /// Deletes every record.
  Future<void> clear();
}

/// Keeps one JSON file per conversation in the app's support directory.
/// Unlike the cache directory, the system never evicts it, and an
/// uninstall deletes it on both platforms. The directory is kept out of
/// device backups, so the history never leaves the device.
class FileChatHistoryStore implements ChatHistoryStore {
  FileChatHistoryStore({
    Future<Directory> Function()? directory,
    Future<void> Function(Directory directory)? excludeFromBackup,
  }) : _directory = directory ?? (() => chatHistoryDirectory(Account.legacyId)),
       _excludeFromBackup = excludeFromBackup ?? excludeDirectoryFromBackup;

  final Future<Directory> Function() _directory;
  final Future<void> Function(Directory directory) _excludeFromBackup;

  Future<File> _file(String id) async =>
      File('${(await _directory()).path}${Platform.pathSeparator}$id.json');

  @override
  Future<List<String>> readAll() async {
    final directory = await _directory();
    if (!await directory.exists()) return const [];
    return [
      await for (final entry in directory.list())
        if (entry is File && entry.path.endsWith('.json'))
          await entry.readAsString(),
    ];
  }

  @override
  Future<void> write(String id, String record) async {
    final file = await _file(id);
    await file.parent.create(recursive: true);
    // Every write, because clear() deletes the directory and the
    // exclusion with it.
    await _excludeFromBackup(file.parent);
    // Write aside and rename, so a crash never leaves half a conversation.
    final pending = File('${file.path}.tmp');
    await pending.writeAsString(record, flush: true);
    await pending.rename(file.path);
  }

  @override
  Future<void> delete(String id) async {
    final file = await _file(id);
    if (await file.exists()) await file.delete();
  }

  @override
  Future<void> clear() async {
    final directory = await _directory();
    if (await directory.exists()) await directory.delete(recursive: true);
  }
}

/// The directory that holds the chat history of the Account [accountId].
Future<Directory> chatHistoryDirectory(String accountId) async {
  final base = await getApplicationSupportDirectory();
  final name = accountScoped('chat_history', accountId);
  return Directory('${base.path}${Platform.pathSeparator}$name');
}

/// The chat history store of the Account with the given id. Tests override
/// it with a fake.
final chatHistoryStoreForAccountProvider =
    Provider.family<ChatHistoryStore, String>(
      (ref, accountId) => FileChatHistoryStore(
        directory: () => chatHistoryDirectory(accountId),
      ),
    );

/// The chat history store of the active Account.
final chatHistoryStoreProvider = Provider<ChatHistoryStore>(
  (ref) => ref.watch(
    chatHistoryStoreForAccountProvider(ref.watch(activeAccountIdProvider)),
  ),
);
