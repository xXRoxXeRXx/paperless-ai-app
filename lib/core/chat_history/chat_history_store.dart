import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// Where past Archive Chats and Document Chats are kept (device seam).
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
/// uninstall deletes it on both platforms.
class FileChatHistoryStore implements ChatHistoryStore {
  FileChatHistoryStore({Future<Directory> Function()? directory})
    : _directory = directory ?? chatHistoryDirectory;

  final Future<Directory> Function() _directory;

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

/// The directory that holds the chat history.
Future<Directory> chatHistoryDirectory() async {
  final base = await getApplicationSupportDirectory();
  return Directory('${base.path}${Platform.pathSeparator}chat_history');
}

/// The chat history store. Tests override it with a fake.
final chatHistoryStoreProvider = Provider<ChatHistoryStore>(
  (ref) => FileChatHistoryStore(),
);
