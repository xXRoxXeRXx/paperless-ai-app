import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/library.dart';
import 'package:paperless_ai/core/lock/app_switcher_privacy.dart';
import 'package:paperless_ai/core/lock/device_authenticator.dart';
import 'package:paperless_ai/core/pinned_documents/pinned_documents_store.dart';
import 'package:paperless_ai/features/documents/presentation/document_invalidation.dart';
import 'package:paperless_ai/features/documents_provider/data/archive_change_signal.dart';
import 'package:paperless_ai/features/file_locations/data/file_locations.dart';
import 'package:paperless_ai/features/file_locations/presentation/file_locations_scope.dart';
import 'package:paperless_ai/l10n/generated/app_localizations.dart';

import '../../support/fake_app_cache.dart';
import '../../support/fake_app_lock.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_pinned_documents_store.dart';
import '../../support/fake_preference_store.dart';
import '../../support/test_container.dart';

class _FakeFileLocations implements FileLocations {
  final published = <FileLocationsState>[];
  final changes = <String>[];
  Object? error;

  @override
  bool isSupported = true;

  @override
  Future<void> publish(FileLocationsState state) async {
    published.add(state);
    if (error case final error?) throw error;
  }

  @override
  Future<void> changed(String accountId) async {
    changes.add(accountId);
    if (error case final error?) throw error;
  }

  int waitingFiles = 0;
  final asked = <String>[];
  List<ArchiveChange> made = [];
  final signal = StreamController<void>.broadcast();

  @override
  Future<int> waiting(String accountId) async {
    asked.add(accountId);
    return error == null ? waitingFiles : throw error!;
  }

  @override
  Stream<void> get archiveChanged => signal.stream;

  @override
  Future<List<ArchiveChange>> takeChanges() async {
    final taken = made;
    made = [];
    return taken;
  }
}

Credentials _credentials(String url) => Credentials(
  url: InstanceUrl.stored(url),
  apiKey: fakeInstanceCredentials.apiKey,
  instanceType: fakeInstanceCredentials.instanceType,
);

void main() {
  late _FakeFileLocations locations;

  setUp(() => locations = _FakeFileLocations());

  Future<ProviderContainer> pump(
    WidgetTester tester, {
    Map<String, String> accounts = const {'anna': 'https://a.example'},
    FakePreferenceStore? preferences,
    FakePinnedDocumentsStore? pinned,
    FakeInstance? instance,
    FakeAppCache? cache,
  }) async {
    final container = testContainer(
      instance: instance ?? FakeInstance(),
      cache: cache,
      preferences: preferences,
      pinnedDocuments: pinned,
      store: FakeCredentialStore()
        ..accounts = AccountList(
          accounts: [
            for (final MapEntry(key: id, value: url) in accounts.entries)
              Account(id: id, credentials: _credentials(url), username: id),
          ],
          activeId: accounts.keys.firstOrNull,
        ),
      overrides: [
        fileLocationsProvider.overrideWithValue(locations),
        deviceAuthenticatorProvider.overrideWithValue(
          FakeDeviceAuthenticator(),
        ),
        appSwitcherPrivacyProvider.overrideWithValue(FakeAppSwitcherPrivacy()),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: FileLocationsScope(child: Scaffold()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('every Account is a location with what is known of it', (
    tester,
  ) async {
    final pinned = FakePinnedDocumentsStore();
    await pinned.save(
      PinnedDocument(documentId: 42, title: 'Bill', pinnedAt: DateTime(2024)),
    );
    await pump(
      tester,
      accounts: {'anna': 'https://a.example', 'ben': 'https://b.example'},
      pinned: pinned,
    );
    final [anna, ben] = locations.published.last.locations;
    expect((anna.account.id, anna.name), ('anna', 'anna · a.example'));
    expect((ben.account.id, ben.name), ('ben', 'ben · b.example'));
    expect(anna.rights, isNotNull);
    expect(anna.pinnedIds, [42]);
    expect(anna.texts.allDocuments, 'All documents');
    // Only the active Account's are known.
    expect(ben.rights, isNull);
    expect(ben.pinnedIds, isNull);
  });

  testWidgets('an Account over plain HTTP gets no location', (tester) async {
    await pump(
      tester,
      accounts: {'anna': 'https://a.example', 'ben': 'http://192.168.1.2'},
    );
    expect(locations.published.last.locations.map((l) => l.account.id), [
      'anna',
    ]);
  });

  testWidgets('signing out takes the location away', (tester) async {
    final container = await pump(tester);
    expect(locations.published.last.locations, hasLength(1));
    // Its timers only run while the test pumps.
    unawaited(
      container.read(connectionControllerProvider.notifier).disconnect(),
    );
    await tester.pumpAndSettle();
    expect(locations.published.last.locations, isEmpty);
  });

  testWidgets('leftovers of an earlier install go without an Account too', (
    tester,
  ) async {
    await pump(tester, accounts: {});
    expect(locations.published.single.json, '[]');
  });

  testWidgets('with the app lock on there is no location', (tester) async {
    await pump(tester, preferences: await lockedPreferences());
    expect(locations.published, isNotEmpty);
    expect(locations.published.expand((s) => s.locations), isEmpty);
  });

  testWidgets('nothing is published where there is no Files app', (
    tester,
  ) async {
    locations.isSupported = false;
    final container = await pump(tester);
    container.read(documentInvalidationProvider).documentsAdded();
    await tester.pumpAndSettle();
    expect(locations.published, isEmpty);
    expect(locations.changes, isEmpty);
  });

  testWidgets('a change in the app reaches the Files app, and a failure '
      'stops nothing', (tester) async {
    locations.error = PlatformException(code: 'failed');
    final container = await pump(tester);
    container.read(documentInvalidationProvider)
      ..documentsAdded()
      ..metadataChanged()
      ..metadataCreated();
    await tester.pumpAndSettle();
    expect(locations.changes, ['anna', 'anna', 'anna']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('what is deleted in the Files app loses its pin', (tester) async {
    final pinned = FakePinnedDocumentsStore();
    for (final id in [41, 42, 43]) {
      await pinned.save(
        PinnedDocument(documentId: id, title: 'Bill', pinnedAt: DateTime(2024)),
      );
    }
    ArchiveChange deleted(String account, int id) => ArchiveChange(
      accountId: account,
      documentId: id,
      kind: ArchiveChangeKind.deleted,
    );
    // While the app was not running, then while it is.
    locations.made = [deleted('anna', 41)];
    await pump(
      tester,
      accounts: {'anna': 'https://a.example', 'ben': 'https://b.example'},
      pinned: pinned,
    );
    expect(pinned.entries.keys, [42, 43]);
    locations.made = [deleted('anna', 42), deleted('ben', 43)];
    locations.signal.add(null);
    await tester.pumpAndSettle();
    expect(pinned.entries, isEmpty);
    expect(locations.published.last.locations.first.pinnedIds, isEmpty);
  });

  testWidgets('files that wait are counted, and a failure counts none', (
    tester,
  ) async {
    final container = await pump(tester);
    locations.waitingFiles = 2;
    expect(await container.read(fileLocationsWaitingProvider)(), 2);
    locations.error = PlatformException(code: 'failed');
    expect(await container.read(fileLocationsWaitingProvider)(), 0);
  });

  testWidgets('the app lock counts the waiting files of every Account', (
    tester,
  ) async {
    final container = await pump(
      tester,
      accounts: {'anna': 'https://a.example', 'ben': 'https://b.example'},
    );
    locations.waitingFiles = 2;
    final waiting = container.read(fileLocationsWaitingProvider);
    expect(await waiting(), 2);
    expect(locations.asked, ['anna']);
    expect(await waiting(everyAccount: true), 4);
    expect(locations.asked, ['anna', 'anna', 'ben']);
  });

  testWidgets('locations that failed are published again on resume', (
    tester,
  ) async {
    void resume() => [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(tester.binding.handleAppLifecycleStateChanged);

    locations.error = PlatformException(code: 'failed');
    await pump(tester);
    final tries = locations.published.length;
    locations.error = null;
    resume();
    await tester.pumpAndSettle();
    expect(locations.published, hasLength(tries + 1));
    expect(locations.published.last.locations, hasLength(1));
    resume();
    await tester.pumpAndSettle();
    expect(locations.published, hasLength(tries + 1));
  });

  for (final (account, offline) in [
    ('anna', false),
    ('ben', false),
    ('ben', true),
  ]) {
    testWidgets('a file changed in the Files app replaces the kept one '
        '($account${offline ? ', offline' : ''})', (tester) async {
      final instance = FakeInstance();
      final old = Uint8List.fromList([1]);
      final cache = FakeAppCache()
        ..entries.addAll({'file/42': old, 'thumb/42': old, 'file/43': old});
      final pinned = FakePinnedDocumentsStore();
      await pinned.save(
        PinnedDocument(documentId: 42, title: 'Bill', pinnedAt: DateTime(2024)),
        fileBytes: old,
        thumbnailBytes: old,
      );
      await pump(
        tester,
        accounts: {'anna': 'https://a.example', 'ben': 'https://b.example'},
        pinned: pinned,
        instance: instance,
        cache: cache,
      );
      if (offline) instance.networkFailure = FakeNetworkFailure.unreachable;
      locations.made = [
        ArchiveChange(
          accountId: account,
          documentId: 42,
          kind: ArchiveChangeKind.file,
        ),
      ];
      locations.signal.add(null);
      await tester.pumpAndSettle();
      expect(pinned.entries.keys, [42]);
      expect(pinned.files[42], offline ? isNull : isNot(old));
      expect(pinned.files.containsKey(42), !offline);
      expect(cache.entries['file/42'], isNot(old));
      expect(cache.entries['file/43'], old);
    });
  }

  test('a location is written as FilesAccount in Swift reads it', () {
    final location = FileLocation(
      account: Account(
        id: 'a1',
        credentials: _credentials('https://archive.example'),
      ),
      name: 'anna',
      texts: (
        allDocuments: 'All',
        libraries: 'Libraries',
        savedViews: 'Views',
        correspondents: 'Correspondents',
        documentTypes: 'Types',
        tags: 'Tags',
        untitled: 'Untitled',
      ),
      rights: (
        hasLibraries: true,
        libraries: const [Library(id: 3, name: 'Home')],
        readsSavedViews: true,
        uploads: true,
        edits: true,
        deletes: false,
        storesVersions: true,
        writableLibraries: const [Library(id: 3, name: 'Home')],
        uploadLibraryId: 3,
      ),
      pinnedIds: const [42],
    );
    final state = FileLocationsState([location]);
    final json = (jsonDecode(state.json) as List).single as Map;
    expect(json, {
      'id': 'a1',
      'name': 'anna',
      'account': containsPair('url', 'https://archive.example'),
      'rights': {
        'hasLibraries': true,
        'libraries': [
          {'id': 3, 'name': 'Home'},
        ],
        'readsSavedViews': true,
        'uploads': true,
        'edits': true,
        'deletes': false,
        'storesVersions': true,
        'writableLibraries': [3],
        'uploadLibrary': 3,
      },
      'pinned': [42],
      'texts': {
        'allDocuments': 'All',
        'libraries': 'Libraries',
        'savedViews': 'Views',
        'correspondents': 'Correspondents',
        'documentTypes': 'Types',
        'tags': 'Tags',
        'untitled': 'Untitled',
      },
    });
    expect('$state', isNot(contains(location.account.credentials.apiKey)));
  });

  testWidgets('the channel is used on iOS only', (tester) async {
    final calls = <MethodCall>[];
    const channel = MethodChannel('paperless_ai/file_locations');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call);
      return switch (call.method) {
        'waiting' => 2,
        'takeChanges' => [
          {'account': 'a1', 'document': 42, 'kind': 'added'},
        ],
        _ => null,
      };
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    const device = DeviceFileLocations();
    await device.changed('a1');
    expect(calls, isEmpty);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await device.changed('a1');
      await device.publish(FileLocationsState(const []));
      expect(await device.waiting('a1'), 2);
      expect(await device.takeChanges(), [
        const ArchiveChange(
          accountId: 'a1',
          documentId: 42,
          kind: ArchiveChangeKind.added,
        ),
      ]);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
    expect(calls.map((c) => (c.method, c.arguments)), [
      ('changed', 'a1'),
      ('publish', '[]'),
      ('waiting', 'a1'),
      ('takeChanges', null),
    ]);
  });
}
