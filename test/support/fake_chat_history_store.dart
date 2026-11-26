import 'package:paperless_ai/core/chat_history/chat_history_store.dart';

/// In-memory stand-in for the on-device chat history (device seam). Keeps
/// what the app stored across provider containers and app pumps that share
/// it, which stands for an app restart.
class FakeChatHistoryStore implements ChatHistoryStore {
  /// The stored conversations as the app wrote them, by conversation id.
  final Map<String, String> records = {};

  int clears = 0;

  @override
  Future<List<String>> readAll() async => records.values.toList();

  @override
  Future<void> write(String id, String record) async => records[id] = record;

  @override
  Future<void> delete(String id) async => records.remove(id);

  @override
  Future<void> clear() async {
    clears++;
    records.clear();
  }
}
