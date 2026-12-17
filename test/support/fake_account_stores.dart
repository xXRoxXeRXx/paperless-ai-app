import 'fake_app_cache.dart';
import 'fake_chat_history_store.dart';
import 'fake_pinned_documents_store.dart';
import 'fake_upload_staging_store.dart';
import 'fake_watched_folder_store.dart';

/// Separate fakes of the device stores that hold one Account's data, one
/// set per Account id, created as the app first uses them. Without it, the
/// test helpers share one fake of each store between every Account.
class FakeAccountStores {
  final Map<String, FakeAppCache> caches = {};
  final Map<String, FakeChatHistoryStore> histories = {};
  final Map<String, FakePinnedDocumentsStore> pinnedDocuments = {};
  final Map<String, FakeUploadStagingStore> uploadStagings = {};
  final Map<String, FakeWatchedFolderStore> watchedFolders = {};

  FakeAppCache cacheOf(String accountId) =>
      caches.putIfAbsent(accountId, FakeAppCache.new);

  FakeChatHistoryStore historyOf(String accountId) =>
      histories.putIfAbsent(accountId, FakeChatHistoryStore.new);

  FakePinnedDocumentsStore pinnedDocumentsOf(String accountId) =>
      pinnedDocuments.putIfAbsent(accountId, FakePinnedDocumentsStore.new);

  FakeUploadStagingStore uploadStagingOf(String accountId) =>
      uploadStagings.putIfAbsent(accountId, FakeUploadStagingStore.new);

  FakeWatchedFolderStore watchedFoldersOf(String accountId) =>
      watchedFolders.putIfAbsent(accountId, FakeWatchedFolderStore.new);
}
