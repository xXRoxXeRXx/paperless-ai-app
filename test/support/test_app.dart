import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/app/app.dart';
import 'package:paperless_ai/core/cache/app_cache.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';

import 'fake_credential_store.dart';
import 'fake_instance.dart';

/// Pumps the whole app with fakes at both seams (Instance HTTP and device).
Future<void> pumpTestApp(
  WidgetTester tester, {
  Locale? locale,
  FakeInstance? instance,
  FakeCredentialStore? store,
  FakeAppCache? cache,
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
      ],
      child: PaperlessAiApp(locale: locale),
    ),
  );
  await tester.pumpAndSettle();
}
