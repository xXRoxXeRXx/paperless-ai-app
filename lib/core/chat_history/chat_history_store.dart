import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../connection/connection_controller.dart';
import '../credentials/account.dart';
import '../storage/private_file_directory.dart';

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
  }) : _files = PrivateFileDirectory(
         directory ?? (() => chatHistoryDirectory(Account.legacyId)),
         excludeFromBackup: excludeFromBackup,
       );

  final PrivateFileDirectory _files;

  @override
  Future<List<String>> readAll() => _files.run(
    (files) async => [
      for (final file in await files.list(suffix: '.json'))
        await file.readAsString(),
    ],
  );

  @override
  Future<void> write(String id, String record) =>
      _files.run((files) => files.writeString('$id.json', record));

  @override
  Future<void> delete(String id) =>
      _files.run((files) => files.delete('$id.json'));

  @override
  Future<void> clear() => _files.run((files) => files.clear());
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
