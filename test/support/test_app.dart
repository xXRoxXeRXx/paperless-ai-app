import 'package:material_ui/material_ui.dart';
import 'package:dio/dio.dart' show HttpClientAdapter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/background/app_locks.dart';
import 'package:paperless_ai/app/app.dart';
import 'package:paperless_ai/core/app_info/app_version.dart';
import 'package:paperless_ai/core/calendar/device_calendar.dart';
import 'package:paperless_ai/core/scan/camera_permission.dart';
import 'package:paperless_ai/core/scan/document_scanner.dart';
import 'package:paperless_ai/core/lock/app_switcher_privacy.dart';
import 'package:paperless_ai/core/links/link_opener.dart';
import 'package:paperless_ai/core/lock/device_authenticator.dart';
import 'package:paperless_ai/core/home_widget/home_widget.dart';
import 'package:paperless_ai/core/shortcuts/app_shortcuts.dart';
import 'package:paperless_ai/core/store_review/store_review.dart';
import 'package:paperless_ai/core/theme/accent_controller.dart';
import 'package:paperless_ai/core/upload/document_picker.dart';
import 'package:paperless_ai/core/upload/share_intake.dart';

import 'fake_folder_access.dart';
import 'fake_watched_folder_store.dart';
import 'fake_account_stores.dart';
import 'fake_app_cache.dart';
import 'fake_app_lock.dart';
import 'fake_app_log_store.dart';
import 'fake_background.dart';
import 'fake_app_shortcuts.dart';
import 'fake_home_widget.dart';
import 'fake_chat_history_store.dart';
import 'fake_credential_store.dart';
import 'fake_device_calendar.dart';
import 'fake_document_picker.dart';
import 'fake_document_scanner.dart';
import 'fake_link_opener.dart';
import 'fake_instance.dart';
import 'fake_local_notifications.dart';
import 'fake_pinned_documents_store.dart';
import 'fake_preference_store.dart';
import 'fake_print_service.dart';
import 'fake_share_intake.dart';
import 'fake_share_service.dart';
import 'fake_store_review.dart';
import 'fake_upload_staging_store.dart';
import 'test_container.dart';

/// Pumps the whole app with fakes at both seams (Instance HTTP and device).
/// [clock] is the current time the app sees, which a test can move on;
/// [now] sets where it starts. [overrides] adds further ones. With [settle]
/// false it returns after the first frame, for a test that holds a request
/// the app waits on with a progress indicator. [httpAdapter] stands in for
/// [instance], such as a fake Paperless-ngx Instance.
Future<void> pumpTestApp(
  WidgetTester tester, {
  Locale? locale,
  FakeInstance? instance,
  HttpClientAdapter? httpAdapter,
  FakeCredentialStore? store,
  FakeAppCache? cache,
  FakeShareService? share,
  FakePrintService? print,
  FakeDeviceCalendar? deviceCalendar,
  FakeChatHistoryStore? history,
  FakePinnedDocumentsStore? pinnedDocuments,
  FakeDocumentPicker? picker,
  ShareIntake? shareIntake,
  FakeAppShortcuts? shortcuts,
  FakeHomeWidget? homeWidget,
  FakeLocalNotifications? notifications,
  FakeUploadStagingStore? uploadStaging,
  FakeWatchedFolderStore? watchedFolders,
  FakeFolderAccess? folders,
  FakeDocumentScanner? scanner,
  FakeCameraPermission? camera,
  FakeDeviceAuthenticator? authenticator,
  FakeClock? clock,
  FakeAppSwitcherPrivacy? switcherPrivacy,
  FakePreferenceStore? preferences,
  FakeLinkOpener? links,
  FakeStoreReview? storeReview,
  FakeAppLogStore? logs,
  FakeAccountStores? accountStores,
  AppLocks? locks,
  FakeQueueChangeSignal? queueChanges,
  FakeDeviceState? device,
  FakeBackgroundScheduler? scheduler,
  DateTime? now,
  String appVersion = '0.1.0 (1)',
  String deviceName = 'Pixel 8',
  Color? systemSeedColor,
  List<Override> overrides = const [],
  bool settle = true,
}) async {
  assert(
    instance == null || httpAdapter == null,
    'Pass either instance or httpAdapter',
  );
  addTearDown(() => _releaseCachedImages(tester));
  final time = clock ?? FakeClock();
  if (now != null) time.now = now;
  await tester.pumpWidget(
    ProviderScope(
      overrides: testOverrides(
        httpAdapter: httpAdapter ?? instance,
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
        clock: time,
        locks: locks,
        queueChanges: queueChanges,
        device: device,
        scheduler: scheduler,
        deviceName: deviceName,
        overrides: [
          deviceCalendarProvider.overrideWithValue(
            deviceCalendar ?? FakeDeviceCalendar(),
          ),
          documentPickerProvider.overrideWithValue(
            picker ?? FakeDocumentPicker(),
          ),
          shareIntakeProvider.overrideWithValue(
            shareIntake ?? FakeShareIntake(),
          ),
          appShortcutsProvider.overrideWithValue(
            shortcuts ?? FakeAppShortcuts(),
          ),
          homeWidgetProvider.overrideWithValue(homeWidget ?? FakeHomeWidget()),
          documentScannerProvider.overrideWithValue(
            scanner ?? FakeDocumentScanner(),
          ),
          cameraPermissionProvider.overrideWithValue(
            camera ?? FakeCameraPermission(),
          ),
          deviceAuthenticatorProvider.overrideWithValue(
            authenticator ?? FakeDeviceAuthenticator(),
          ),
          appSwitcherPrivacyProvider.overrideWithValue(
            switcherPrivacy ?? FakeAppSwitcherPrivacy(),
          ),
          linkOpenerProvider.overrideWithValue(links ?? FakeLinkOpener()),
          storeReviewProvider.overrideWithValue(
            storeReview ?? FakeStoreReview(),
          ),
          appVersionProvider.overrideWithValue(AsyncData(appVersion)),
          systemSeedColorProvider.overrideWithValue(AsyncData(systemSeedColor)),
          ...overrides,
        ],
      ),
      child: PaperlessAiApp(locale: locale),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}

/// Lets go of the images the app left in the global [ImageCache].
///
/// Images are decoded outside the test's fake clock, so a decode may still
/// run when the test ends and keep its image alive in the cache. Flutter
/// clears the cache only when the next test starts, so after the last test
/// of a file leak tracking would report the image's keep-alive handle. The
/// cache disposes that handle after the next frame; a tear-down cannot
/// pump, so it runs that frame itself.
Future<void> _releaseCachedImages(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  imageCache
    ..clear()
    ..clearLiveImages();
  tester.binding
    ..handleBeginFrame(null)
    ..handleDrawFrame();
}
