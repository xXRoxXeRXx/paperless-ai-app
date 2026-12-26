import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/app/app_messenger.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/lock/app_switcher_privacy.dart';
import 'package:paperless_ai/core/lock/device_authenticator.dart';
import 'package:paperless_ai/features/documents_provider/data/archive_change_signal.dart';
import 'package:paperless_ai/features/documents_provider/data/change_kept_notice.dart';
import 'package:paperless_ai/features/documents_provider/data/provider_roots.dart';
import 'package:paperless_ai/features/documents_provider/presentation/documents_provider_scope.dart';
import 'package:paperless_ai/l10n/generated/app_localizations.dart';

import '../../support/fake_app_lock.dart';
import '../../support/fake_archive_change_signal.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_preference_store.dart';
import '../../support/test_container.dart';

class _FakeProviderRoots implements ProviderRoots {
  final published = <ProviderState>[];

  @override
  Future<void> publish(ProviderState state) async => published.add(state);
}

void main() {
  late _FakeProviderRoots roots;

  setUp(() => roots = _FakeProviderRoots());

  Future<ProviderContainer> pump(
    WidgetTester tester, {
    List<String> accounts = const ['anna'],
    FakePreferenceStore? preferences,
  }) async {
    final container = testContainer(
      instance: FakeInstance(),
      preferences: preferences,
      store: FakeCredentialStore()
        ..accounts = AccountList(
          accounts: [
            for (final id in accounts)
              Account(
                id: id,
                credentials: fakeInstanceCredentials,
                username: id,
              ),
          ],
          activeId: accounts.firstOrNull,
        ),
      overrides: [
        providerRootsProvider.overrideWithValue(roots),
        deviceAuthenticatorProvider.overrideWithValue(
          FakeDeviceAuthenticator(),
        ),
        appSwitcherPrivacyProvider.overrideWithValue(FakeAppSwitcherPrivacy()),
        archiveChangeSignalProvider.overrideWithValue(
          FakeArchiveChangeSignal(),
        ),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          scaffoldMessengerKey: container.read(appMessengerProvider).key,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const DocumentsProviderScope(child: Scaffold()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('every Account is a location, named by user and host', (
    tester,
  ) async {
    await pump(tester, accounts: ['anna', 'ben']);
    final host = Uri.parse(fakeInstanceCredentials.url.toString()).host;
    final state = roots.published.last;
    expect(state.roots.map((r) => (r.accountId, r.summary)), [
      ('anna', 'anna · $host'),
      ('ben', 'ben · $host'),
    ]);
    // Only the active Account's rights are known.
    expect(state.roots.map((r) => r.canCreate), [true, null]);
    expect(state.lockTimeout, isNull);
  });

  testWidgets('signing out takes the location away', (tester) async {
    final container = await pump(tester);
    expect(roots.published.last.roots, hasLength(1));
    // Its timers only run while the test pumps.
    unawaited(
      container.read(connectionControllerProvider.notifier).disconnect(),
    );
    await tester.pumpAndSettle();
    expect(roots.published.last.roots, isEmpty);
  });

  testWidgets('a change kept without a notification is told in the app, once', (
    tester,
  ) async {
    final preferences = FakePreferenceStore();
    await ChangeKeptNotice(preferences).leave();
    await pump(tester, preferences: preferences);
    expect(find.textContaining('could not be saved'), findsOneWidget);
    expect(await ChangeKeptNotice(preferences).take(), isFalse);
  });

  testWidgets('without an Account there is no location', (tester) async {
    await pump(tester, accounts: []);
    expect(roots.published.last.roots, isEmpty);
  });

  testWidgets('the app lock and its time reach the file picker', (
    tester,
  ) async {
    await pump(
      tester,
      preferences: await lockedPreferences(timeout: const Duration(minutes: 5)),
    );
    expect(
      roots.published.map((s) => s.lockTimeout),
      everyElement(const Duration(minutes: 5)),
    );
    expect(roots.published.last.toJson()['lockTimeoutSeconds'], 300);
  });
}
