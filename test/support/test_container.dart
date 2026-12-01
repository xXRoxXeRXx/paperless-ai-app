import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/app_info/device_name.dart';
import 'package:paperless_ai/core/cache/app_cache.dart';
import 'package:paperless_ai/core/chat_history/chat_history_store.dart';
import 'package:paperless_ai/core/clock/now.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/logging/app_log.dart';
import 'package:paperless_ai/core/preferences/preference_store.dart';
import 'package:paperless_ai/core/share/share_service.dart';
import 'package:paperless_ai/core/upload/upload_staging_store.dart';

import 'fake_app_cache.dart';
import 'fake_app_lock.dart';
import 'fake_app_log_store.dart';
import 'fake_chat_history_store.dart';
import 'fake_credential_store.dart';
import 'fake_instance.dart';
import 'fake_preference_store.dart';
import 'fake_share_service.dart';
import 'fake_upload_staging_store.dart';

/// A [ProviderContainer] with fakes at both seams (Instance HTTP and the
/// device stores a connection touches), disposed after the test. Pass a
/// fake to look at it in the test; [overrides] adds further ones.
ProviderContainer testContainer({
  FakeInstance? instance,
  FakeCredentialStore? store,
  FakeAppCache? cache,
  FakeShareService? share,
  FakeChatHistoryStore? history,
  FakePreferenceStore? preferences,
  FakeUploadStagingStore? uploadStaging,
  FakeAppLogStore? logs,
  FakeClock? clock,
  String deviceName = 'Pixel 8',
  List<Override> overrides = const [],
}) {
  final time = clock ?? FakeClock();
  final container = ProviderContainer(
    overrides: [
      instanceHttpAdapterProvider.overrideWithValue(instance ?? FakeInstance()),
      credentialStoreProvider.overrideWithValue(store ?? FakeCredentialStore()),
      appCacheProvider.overrideWithValue(cache ?? FakeAppCache()),
      shareServiceProvider.overrideWithValue(share ?? FakeShareService()),
      chatHistoryStoreProvider.overrideWithValue(
        history ?? FakeChatHistoryStore(),
      ),
      preferenceStoreProvider.overrideWithValue(
        preferences ?? FakePreferenceStore(),
      ),
      uploadStagingStoreProvider.overrideWithValue(
        uploadStaging ?? FakeUploadStagingStore(),
      ),
      appLogStoreProvider.overrideWithValue(logs ?? FakeAppLogStore()),
      nowProvider.overrideWithValue(time.call),
      deviceNameProvider.overrideWithValue(AsyncData(deviceName)),
      ...overrides,
    ],
  );
  addTearDown(container.dispose);
  return container;
}
