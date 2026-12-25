import 'package:dio/dio.dart' show HttpClientAdapter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/app_info/device_name.dart';
import 'package:paperless_ai/core/background/app_locks.dart';
import 'package:paperless_ai/core/background/background_scheduler.dart';
import 'package:paperless_ai/core/background/device_state.dart';
import 'package:paperless_ai/core/background/queue_change_signal.dart';
import 'package:paperless_ai/core/cache/app_cache.dart';
import 'package:paperless_ai/core/chat_history/chat_history_store.dart';
import 'package:paperless_ai/core/clock/now.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/instance/client_certificate.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/logging/app_log.dart';
import 'package:paperless_ai/core/notifications/local_notifications.dart';
import 'package:paperless_ai/core/pinned_documents/pinned_documents_store.dart';
import 'package:paperless_ai/core/preferences/preference_store.dart';
import 'package:paperless_ai/core/print/print_service.dart';
import 'package:paperless_ai/core/share/share_service.dart';
import 'package:paperless_ai/core/upload/folder_access.dart';
import 'package:paperless_ai/core/upload/upload_staging_store.dart';
import 'package:paperless_ai/core/upload/watched_folder_store.dart';

import 'fake_account_stores.dart';
import 'fake_app_cache.dart';
import 'fake_app_lock.dart';
import 'fake_app_log_store.dart';
import 'fake_background.dart';
import 'fake_chat_history_store.dart';
import 'fake_credential_store.dart';
import 'fake_folder_access.dart';
import 'fake_instance.dart';
import 'fake_local_notifications.dart';
import 'fake_pinned_documents_store.dart';
import 'fake_preference_store.dart';
import 'fake_print_service.dart';
import 'fake_share_service.dart';
import 'fake_upload_staging_store.dart';
import 'fake_watched_folder_store.dart';

/// A [ProviderContainer] with fakes at both seams (Instance HTTP and the
/// device stores an Account touches), disposed after the test. Pass a
/// fake to look at it in the test; [overrides] adds further ones.
///
/// [httpAdapter] stands in for [instance] at the Instance HTTP seam, for
/// a test that needs raw responses the fake Instance does not give.
///
/// [cache], [history], [uploadStaging] and [watchedFolders] stand for every
/// Account's store,
/// unless [accountStores] gives each Account its own. With
/// [realAccountStores] none is faked: the app's own stores work on the
/// directories `path_provider` names, which the test has to stand in for.
///
/// [presentedCertificates] collects the Client Certificate (or null) of
/// every Instance client made, in order.
ProviderContainer testContainer({
  FakeInstance? instance,
  HttpClientAdapter? httpAdapter,
  List<ClientCertificate?>? presentedCertificates,
  FakeCredentialStore? store,
  FakeAppCache? cache,
  FakeShareService? share,
  FakePrintService? print,
  FakeLocalNotifications? notifications,
  FakeChatHistoryStore? history,
  FakePinnedDocumentsStore? pinnedDocuments,
  FakePreferenceStore? preferences,
  FakeUploadStagingStore? uploadStaging,
  FakeWatchedFolderStore? watchedFolders,
  FakeFolderAccess? folders,
  FakeAppLogStore? logs,
  FakeAccountStores? accountStores,
  bool realAccountStores = false,
  AppLocks? locks,
  FakeQueueChangeSignal? queueChanges,
  FakeDeviceState? device,
  FakeBackgroundScheduler? scheduler,
  FakeClock? clock,
  String deviceName = 'Pixel 8',
  List<Override> overrides = const [],
}) {
  assert(
    instance == null || httpAdapter == null,
    'Pass either instance or httpAdapter',
  );
  final container = ProviderContainer(
    overrides: testOverrides(
      httpAdapter: httpAdapter ?? instance,
      presentedCertificates: presentedCertificates,
      store: store,
      cache: cache,
      share: share,
      print: print,
      notifications: notifications,
      history: history,
      pinnedDocuments: pinnedDocuments,
      preferences: preferences,
      uploadStaging: uploadStaging,
      watchedFolders: watchedFolders,
      folders: folders,
      logs: logs,
      accountStores: accountStores,
      realAccountStores: realAccountStores,
      clock: clock,
      locks: locks,
      queueChanges: queueChanges,
      device: device,
      scheduler: scheduler,
      deviceName: deviceName,
      overrides: overrides,
    ),
  );
  addTearDown(container.dispose);
  return container;
}

/// The overrides [testContainer] and `pumpTestApp` share: fakes at the
/// Instance HTTP seam and the device stores an Account touches, each a
/// fresh fake unless given. [overrides] come last.
List<Override> testOverrides({
  HttpClientAdapter? httpAdapter,
  List<ClientCertificate?>? presentedCertificates,
  FakeCredentialStore? store,
  FakeAppCache? cache,
  FakeShareService? share,
  FakePrintService? print,
  FakeLocalNotifications? notifications,
  FakeChatHistoryStore? history,
  FakePinnedDocumentsStore? pinnedDocuments,
  FakePreferenceStore? preferences,
  FakeUploadStagingStore? uploadStaging,
  FakeWatchedFolderStore? watchedFolders,
  FakeFolderAccess? folders,
  FakeAppLogStore? logs,
  FakeAccountStores? accountStores,
  bool realAccountStores = false,
  FakeClock? clock,
  AppLocks? locks,
  FakeQueueChangeSignal? queueChanges,
  FakeDeviceState? device,
  FakeBackgroundScheduler? scheduler,
  String deviceName = 'Pixel 8',
  List<Override> overrides = const [],
}) => [
  // One fake for every client, so it keeps its state across them.
  instanceHttpAdapterFactoryProvider.overrideWithValue(
    _sameAdapter(httpAdapter ?? FakeInstance(), presentedCertificates),
  ),
  credentialStoreProvider.overrideWithValue(store ?? FakeCredentialStore()),
  if (!realAccountStores)
    ...accountStoreOverrides(
      cache: cache,
      history: history,
      pinnedDocuments: pinnedDocuments,
      uploadStaging: uploadStaging,
      watchedFolders: watchedFolders,
      accountStores: accountStores,
    ),
  folderAccessProvider.overrideWithValue(folders ?? FakeFolderAccess()),
  appLocksProvider.overrideWithValue(locks ?? InProcessAppLocks()),
  queueChangeSignalProvider.overrideWithValue(
    queueChanges ?? FakeQueueChangeSignal(),
  ),
  deviceStateProvider.overrideWithValue(device ?? FakeDeviceState()),
  backgroundSchedulerProvider.overrideWithValue(
    scheduler ?? FakeBackgroundScheduler(),
  ),
  shareServiceProvider.overrideWithValue(share ?? FakeShareService()),
  printServiceProvider.overrideWithValue(print ?? FakePrintService()),
  localNotificationsProvider.overrideWithValue(
    notifications ?? FakeLocalNotifications(),
  ),
  preferenceStoreProvider.overrideWithValue(
    preferences ?? FakePreferenceStore(),
  ),
  appLogStoreProvider.overrideWithValue(logs ?? FakeAppLogStore()),
  nowProvider.overrideWithValue((clock ?? FakeClock()).call),
  deviceNameProvider.overrideWithValue(AsyncData(deviceName)),
  ...overrides,
];

/// Overrides of the stores that hold one Account's data: [accountStores]
/// when given, else one shared fake of each for every Account.
List<Override> accountStoreOverrides({
  FakeAppCache? cache,
  FakeChatHistoryStore? history,
  FakePinnedDocumentsStore? pinnedDocuments,
  FakeUploadStagingStore? uploadStaging,
  FakeWatchedFolderStore? watchedFolders,
  FakeAccountStores? accountStores,
}) {
  final sharedCache = cache ?? FakeAppCache();
  final sharedHistory = history ?? FakeChatHistoryStore();
  final sharedPinned = pinnedDocuments ?? FakePinnedDocumentsStore();
  final sharedStaging = uploadStaging ?? FakeUploadStagingStore();
  final sharedWatched = watchedFolders ?? FakeWatchedFolderStore();
  return [
    appCacheForAccountProvider.overrideWith(
      (ref, id) => accountStores?.cacheOf(id) ?? sharedCache,
    ),
    chatHistoryStoreForAccountProvider.overrideWith(
      (ref, id) => accountStores?.historyOf(id) ?? sharedHistory,
    ),
    pinnedDocumentsStoreForAccountProvider.overrideWith(
      (ref, id) => accountStores?.pinnedDocumentsOf(id) ?? sharedPinned,
    ),
    uploadStagingStoreForAccountProvider.overrideWith(
      (ref, id) => accountStores?.uploadStagingOf(id) ?? sharedStaging,
    ),
    watchedFolderStoreForAccountProvider.overrideWith(
      (ref, id) => accountStores?.watchedFoldersOf(id) ?? sharedWatched,
    ),
  ];
}

InstanceHttpAdapterFactory _sameAdapter(
  HttpClientAdapter adapter,
  List<ClientCertificate?>? presented,
) => (certificate, {required plainHttp}) {
  presented?.add(certificate);
  return adapter;
};
