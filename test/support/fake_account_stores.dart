import 'fake_app_cache.dart';
import 'fake_chat_history_store.dart';
import 'fake_upload_staging_store.dart';

/// Separate fakes of the device stores that hold one Account's data, one
/// set per Account id, created as the app first uses them. Without it, the
/// test helpers share one fake of each store between every Account.
class FakeAccountStores {
  final Map<String, FakeAppCache> caches = {};
  final Map<String, FakeChatHistoryStore> histories = {};
  final Map<String, FakeUploadStagingStore> uploadStagings = {};

  FakeAppCache cacheOf(String accountId) =>
      caches.putIfAbsent(accountId, FakeAppCache.new);

  FakeChatHistoryStore historyOf(String accountId) =>
      histories.putIfAbsent(accountId, FakeChatHistoryStore.new);

  FakeUploadStagingStore uploadStagingOf(String accountId) =>
      uploadStagings.putIfAbsent(accountId, FakeUploadStagingStore.new);
}
