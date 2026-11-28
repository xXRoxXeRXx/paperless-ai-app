import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/app_info/device_name.dart';
import 'package:paperless_ai/core/cache/app_cache.dart';
import 'package:paperless_ai/core/chat_history/chat_history_store.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/install/install_marker.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/logging/app_log.dart';
import 'package:paperless_ai/core/preferences/preference_store.dart';
import 'package:paperless_ai/core/upload/pending_upload_store.dart';

import 'fake_app_log_store.dart';
import 'fake_chat_history_store.dart';
import 'fake_credential_store.dart';
import 'fake_install_marker.dart';
import 'fake_instance.dart';
import 'fake_pending_upload_store.dart';
import 'fake_preference_store.dart';

/// A [ProviderContainer] with fakes at both seams (Instance HTTP and the
/// device stores a connection touches), disposed after the test. Pass a
/// fake to look at it in the test; [overrides] adds further ones.
ProviderContainer testContainer({
  FakeInstance? instance,
  FakeCredentialStore? store,
  FakeAppCache? cache,
  FakeInstallMarker? marker,
  FakeChatHistoryStore? history,
  FakePendingUploadStore? pendingUploads,
  FakePreferenceStore? preferences,
  FakeAppLogStore? logs,
  String deviceName = 'Pixel 8',
  List<Override> overrides = const [],
}) {
  final container = ProviderContainer(
    overrides: [
      instanceHttpAdapterProvider.overrideWithValue(instance ?? FakeInstance()),
      credentialStoreProvider.overrideWithValue(store ?? FakeCredentialStore()),
      appCacheProvider.overrideWithValue(cache ?? FakeAppCache()),
      installMarkerProvider.overrideWithValue(marker ?? FakeInstallMarker()),
      chatHistoryStoreProvider.overrideWithValue(
        history ?? FakeChatHistoryStore(),
      ),
      pendingUploadStoreProvider.overrideWithValue(
        pendingUploads ?? FakePendingUploadStore(),
      ),
      preferenceStoreProvider.overrideWithValue(
        preferences ?? FakePreferenceStore(),
      ),
      appLogStoreProvider.overrideWithValue(logs ?? FakeAppLogStore()),
      deviceNameProvider.overrideWithValue(AsyncData(deviceName)),
      ...overrides,
    ],
  );
  addTearDown(container.dispose);
  return container;
}
