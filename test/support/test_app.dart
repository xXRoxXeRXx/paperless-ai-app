import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/app/app.dart';
import 'package:paperless_ai/core/app_info/app_version.dart';
import 'package:paperless_ai/core/app_info/device_name.dart';
import 'package:paperless_ai/core/calendar/device_calendar.dart';
import 'package:paperless_ai/core/clock/now.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/preferences/preference_store.dart';
import 'package:paperless_ai/core/scan/camera_permission.dart';
import 'package:paperless_ai/core/scan/document_scanner.dart';
import 'package:paperless_ai/core/lock/app_switcher_privacy.dart';
import 'package:paperless_ai/core/links/link_opener.dart';
import 'package:paperless_ai/core/lock/device_authenticator.dart';
import 'package:paperless_ai/core/logging/app_log.dart';
import 'package:paperless_ai/core/notifications/local_notifications.dart';
import 'package:paperless_ai/core/share/share_service.dart';
import 'package:paperless_ai/core/shortcuts/app_shortcuts.dart';
import 'package:paperless_ai/core/theme/accent_controller.dart';
import 'package:paperless_ai/core/upload/document_picker.dart';
import 'package:paperless_ai/core/upload/share_intake.dart';

import 'fake_account_stores.dart';
import 'fake_app_cache.dart';
import 'fake_app_lock.dart';
import 'fake_app_log_store.dart';
import 'fake_app_shortcuts.dart';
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
import 'fake_share_intake.dart';
import 'fake_share_service.dart';
import 'fake_upload_staging_store.dart';
import 'test_container.dart';

/// Pumps the whole app with fakes at both seams (Instance HTTP and device).
/// [clock] is the current time the app sees, which a test can move on;
/// [now] sets where it starts. [overrides] adds further ones.
Future<void> pumpTestApp(
  WidgetTester tester, {
  Locale? locale,
  FakeInstance? instance,
  FakeCredentialStore? store,
  FakeAppCache? cache,
  FakeShareService? share,
  FakeDeviceCalendar? deviceCalendar,
  FakeChatHistoryStore? history,
  FakePinnedDocumentsStore? pinnedDocuments,
  FakeDocumentPicker? picker,
  FakeShareIntake? shareIntake,
  FakeAppShortcuts? shortcuts,
  FakeLocalNotifications? notifications,
  FakeUploadStagingStore? uploadStaging,
  FakeDocumentScanner? scanner,
  FakeCameraPermission? camera,
  FakeDeviceAuthenticator? authenticator,
  FakeClock? clock,
  FakeAppSwitcherPrivacy? switcherPrivacy,
  FakePreferenceStore? preferences,
  FakeLinkOpener? links,
  FakeAppLogStore? logs,
  FakeAccountStores? accountStores,
  DateTime? now,
  String appVersion = '0.1.0 (1)',
  String deviceName = 'Pixel 8',
  Color? systemSeedColor,
  List<Override> overrides = const [],
}) async {
  final time = clock ?? FakeClock();
  if (now != null) time.now = now;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        instanceHttpAdapterProvider.overrideWithValue(
          instance ?? FakeInstance(),
        ),
        credentialStoreProvider.overrideWithValue(
          store ?? FakeCredentialStore(),
        ),
        ...accountStoreOverrides(
          cache: cache,
          history: history,
          pinnedDocuments: pinnedDocuments,
          uploadStaging: uploadStaging,
          accountStores: accountStores,
        ),
        shareServiceProvider.overrideWithValue(share ?? FakeShareService()),
        deviceCalendarProvider.overrideWithValue(
          deviceCalendar ?? FakeDeviceCalendar(),
        ),
        documentPickerProvider.overrideWithValue(
          picker ?? FakeDocumentPicker(),
        ),
        shareIntakeProvider.overrideWithValue(shareIntake ?? FakeShareIntake()),
        localNotificationsProvider.overrideWithValue(
          notifications ?? FakeLocalNotifications(),
        ),
        appShortcutsProvider.overrideWithValue(shortcuts ?? FakeAppShortcuts()),
        documentScannerProvider.overrideWithValue(
          scanner ?? FakeDocumentScanner(),
        ),
        cameraPermissionProvider.overrideWithValue(
          camera ?? FakeCameraPermission(),
        ),
        deviceAuthenticatorProvider.overrideWithValue(
          authenticator ?? FakeDeviceAuthenticator(),
        ),
        nowProvider.overrideWithValue(time.call),
        appSwitcherPrivacyProvider.overrideWithValue(
          switcherPrivacy ?? FakeAppSwitcherPrivacy(),
        ),
        preferenceStoreProvider.overrideWithValue(
          preferences ?? FakePreferenceStore(),
        ),
        linkOpenerProvider.overrideWithValue(links ?? FakeLinkOpener()),
        appLogStoreProvider.overrideWithValue(logs ?? FakeAppLogStore()),
        appVersionProvider.overrideWithValue(AsyncData(appVersion)),
        deviceNameProvider.overrideWithValue(AsyncData(deviceName)),
        systemSeedColorProvider.overrideWithValue(AsyncData(systemSeedColor)),
        ...overrides,
      ],
      child: PaperlessAiApp(locale: locale),
    ),
  );
  await tester.pumpAndSettle();
}
