import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/app/app.dart';
import 'package:paperless_ai/core/app_info/app_version.dart';
import 'package:paperless_ai/core/cache/app_cache.dart';
import 'package:paperless_ai/core/chat_history/chat_history_store.dart';
import 'package:paperless_ai/core/clock/now.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/preferences/preference_store.dart';
import 'package:paperless_ai/core/scan/camera_permission.dart';
import 'package:paperless_ai/core/scan/document_scanner.dart';
import 'package:paperless_ai/core/install/install_marker.dart';
import 'package:paperless_ai/core/lock/app_switcher_privacy.dart';
import 'package:paperless_ai/core/lock/device_authenticator.dart';
import 'package:paperless_ai/core/share/share_service.dart';
import 'package:paperless_ai/core/upload/document_picker.dart';
import 'package:paperless_ai/core/upload/pending_upload_store.dart';
import 'package:paperless_ai/core/upload/share_intake.dart';
import 'package:paperless_ai/features/app_lock/presentation/app_lock_controller.dart';

import 'fake_app_lock.dart';
import 'fake_chat_history_store.dart';
import 'fake_credential_store.dart';
import 'fake_document_picker.dart';
import 'fake_document_scanner.dart';
import 'fake_install_marker.dart';
import 'fake_instance.dart';
import 'fake_pending_upload_store.dart';
import 'fake_preference_store.dart';
import 'fake_share_intake.dart';
import 'fake_share_service.dart';

/// Pumps the whole app with fakes at both seams (Instance HTTP and device).
/// [now] pins the current time the screens see. [overrides] adds further
/// ones.
Future<void> pumpTestApp(
  WidgetTester tester, {
  Locale? locale,
  FakeInstance? instance,
  FakeCredentialStore? store,
  FakeAppCache? cache,
  FakeInstallMarker? marker,
  FakeShareService? share,
  FakeChatHistoryStore? history,
  FakeDocumentPicker? picker,
  FakeShareIntake? shareIntake,
  FakeDocumentScanner? scanner,
  FakeCameraPermission? camera,
  FakePendingUploadStore? pendingUploads,
  FakeDeviceAuthenticator? authenticator,
  FakeClock? clock,
  FakeAppSwitcherPrivacy? switcherPrivacy,
  FakePreferenceStore? preferences,
  DateTime? now,
  String appVersion = '0.1.0 (1)',
  List<Override> overrides = const [],
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        instanceHttpAdapterProvider.overrideWithValue(
          instance ?? FakeInstance(),
        ),
        credentialStoreProvider.overrideWithValue(
          store ?? FakeCredentialStore(),
        ),
        appCacheProvider.overrideWithValue(cache ?? FakeAppCache()),
        installMarkerProvider.overrideWithValue(marker ?? FakeInstallMarker()),
        shareServiceProvider.overrideWithValue(share ?? FakeShareService()),
        chatHistoryStoreProvider.overrideWithValue(
          history ?? FakeChatHistoryStore(),
        ),
        documentPickerProvider.overrideWithValue(
          picker ?? FakeDocumentPicker(),
        ),
        shareIntakeProvider.overrideWithValue(shareIntake ?? FakeShareIntake()),
        documentScannerProvider.overrideWithValue(
          scanner ?? FakeDocumentScanner(),
        ),
        cameraPermissionProvider.overrideWithValue(
          camera ?? FakeCameraPermission(),
        ),
        pendingUploadStoreProvider.overrideWithValue(
          pendingUploads ?? FakePendingUploadStore(),
        ),
        deviceAuthenticatorProvider.overrideWithValue(
          authenticator ?? FakeDeviceAuthenticator(),
        ),
        appLockClockProvider.overrideWithValue((clock ?? FakeClock()).call),
        appSwitcherPrivacyProvider.overrideWithValue(
          switcherPrivacy ?? FakeAppSwitcherPrivacy(),
        ),
        preferenceStoreProvider.overrideWithValue(
          preferences ?? FakePreferenceStore(),
        ),
        appVersionProvider.overrideWithValue(AsyncData(appVersion)),
        if (now != null) nowProvider.overrideWithValue(() => now),
        ...overrides,
      ],
      child: PaperlessAiApp(locale: locale),
    ),
  );
  await tester.pumpAndSettle();
}
