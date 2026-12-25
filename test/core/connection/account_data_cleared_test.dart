import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/cache/app_cache.dart';
import 'package:paperless_ai/core/chat_history/chat_history_store.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/page_edits/pending_page_edits_store.dart';
import 'package:paperless_ai/core/pinned_documents/pinned_documents_store.dart';
import 'package:paperless_ai/core/search_history/search_history_store.dart';
import 'package:paperless_ai/core/upload/upload_file.dart';
import 'package:paperless_ai/core/upload/upload_library_store.dart';
import 'package:paperless_ai/core/upload/upload_queue_store.dart';
import 'package:paperless_ai/core/upload/upload_staging_store.dart';
import 'package:paperless_ai/core/upload/watched_folder_store.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_preference_store.dart';
import '../../support/test_container.dart';

typedef _Fill = Future<void> Function(ProviderContainer c, String accountId);

final _bytes = Uint8List.fromList([1, 2, 3]);

/// How to put data into each store of an Account, by the name the store
/// passes to `accountScoped`, as written in the source.
final _stores = <String, _Fill>{
  'instance_cache': (c, id) =>
      c.read(appCacheForAccountProvider(id)).write('thumb/42', _bytes),
  'chat_history': (c, id) =>
      c.read(chatHistoryStoreForAccountProvider(id)).write('chat-1', '{}'),
  'pinned_documents': (c, id) => c
      .read(pinnedDocumentsStoreForAccountProvider(id))
      .save(
        PinnedDocument(
          documentId: 42,
          title: 'Letter',
          pinnedAt: DateTime.utc(2026, 12),
        ),
        fileBytes: _bytes,
        thumbnailBytes: _bytes,
      ),
  r'search_history_${kind.name}': (c, id) async {
    for (final kind in SearchKind.values) {
      await c.read(searchHistoryStoreForAccountProvider(id)).write(kind, [
        'invoice',
      ]);
    }
  },
  'upload_library': (c, id) => c
      .read(uploadLibraryStoreForAccountProvider(id))
      .write(const UploadLibrary(id: 1, name: 'Home')),
  'pending_page_edits': (c, id) => c
      .read(pendingPageEditsStoreForAccountProvider(id))
      .add(const PendingPageEdit(documentId: 42, taskId: 'task-1')),
  'upload_queue': (c, id) =>
      c.read(uploadQueueStoreForAccountProvider(id)).write(const [
        PersistedUploadItem(
          id: 'upload-1',
          fileName: 'Letter.pdf',
          kind: PersistedUploadKind.waiting,
          createdAtMs: 0,
        ),
      ]),
  'upload_staging': (c, id) => c
      .read(uploadStagingStoreForAccountProvider(id))
      .stage('upload-1', UploadFile.fromBytes(_bytes, name: 'Letter.pdf')),
  'watched_folders': (c, id) => c
      .read(watchedFolderStoreForAccountProvider(id))
      .update(
        (_) => const WatchedFolderState(
          folders: [
            WatchedFolder(
              id: 'folder-1',
              uri: 'content://scans',
              name: 'Scans',
            ),
          ],
        ),
      ),
};

/// The names passed to `accountScoped` that name a lock, which holds no
/// data of the Account.
const _locks = {
  'account-data',
  'upload-send',
  'watched-folder-sync',
  'watched-folder-store',
};

/// Every name the app passes to `accountScoped`, as written in the source.
Set<String> _accountScopedNames() {
  final use = RegExp(r'(?<!String )\baccountScoped\(');
  final literal = RegExp(r'''\s*(['"])(.*?)\1\s*,''');
  final names = <String>{};
  for (final file in Directory('lib').listSync(recursive: true)) {
    if (file is! File || !file.path.endsWith('.dart')) continue;
    final source = file.readAsStringSync();
    for (final match in use.allMatches(source)) {
      final name = literal.matchAsPrefix(source, match.end)?.group(2);
      if (name == null) {
        fail(
          '${file.path} calls accountScoped without a string literal as its '
          'name, so this test cannot tell which store that is.',
        );
      }
      names.add(name);
    }
  }
  return names;
}

/// Matches what [name], as written in the source, is called for
/// [accountId]; an interpolation in it stands for any text.
RegExp _scopedName(String name, String accountId) {
  final fixed = name.split(RegExp(r'\$\{[^}]*\}|\$\w+')).map(RegExp.escape);
  return RegExp('^${fixed.join('.+')}-${RegExp.escape(accountId)}\$');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late Directory device;
  late FakePreferenceStore preferences;

  setUp(() {
    device = Directory.systemTemp.createTempSync('account_data');
    preferences = FakePreferenceStore();
    messenger.setMockMethodCallHandler(
      pathProvider,
      (call) async => '${device.path}${Platform.pathSeparator}${call.method}',
    );
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(pathProvider, null);
    device.deleteSync(recursive: true);
  });

  /// What the device keeps for the Account [accountId]: contents by where
  /// they are, the parts of a place separated by `/`.
  Map<String, String> dataOf(String accountId) => {
    for (final entry in device.listSync(recursive: true))
      if (entry is File)
        entry.path
            .substring(device.path.length + 1)
            .replaceAll(Platform.pathSeparator, '/'): base64Encode(
          entry.readAsBytesSync(),
        ),
    for (final MapEntry(:key, :value) in preferences.values.entries)
      'preferences/$key': '$value',
  }..removeWhere((place, _) => !place.contains(accountId));

  test('knows every store that names its data with accountScoped', () {
    final known = {..._stores.keys, ..._locks};
    final found = _accountScopedNames();

    expect(
      found.difference(known),
      isEmpty,
      reason:
          'A new store of an Account: clear it in '
          'ConnectionController._clearAccountData and add how to fill it to '
          '_stores here. If the name is only a lock, add it to _locks.',
    );
    expect(
      known.difference(found),
      isEmpty,
      reason: 'No longer in the app: remove it from _stores or _locks here.',
    );
  });

  test('signing out leaves nothing in any store of the Account and keeps '
      'the data of the other', () async {
    final container = testContainer(
      instance: FakeInstance(),
      store: twoAccountsStore(),
      preferences: preferences,
      realAccountStores: true,
    );
    await container.read(connectionControllerProvider.future);
    for (final id in ['a1', 'b2']) {
      for (final MapEntry(key: name, value: fill) in _stores.entries) {
        await fill(container, id);
        expect(
          dataOf(id).keys.expand((place) => place.split('/')),
          contains(matches(_scopedName(name, id))),
          reason: 'Filling the store "$name" stored nothing under its name.',
        );
      }
    }
    final kept = dataOf('b2');

    await container.read(connectionControllerProvider.notifier).disconnect();

    expect(container.read(activeAccountIdProvider), 'b2');
    expect(
      dataOf('a1').keys,
      isEmpty,
      reason:
          'Signing out left this on the device: clear its store in '
          'ConnectionController._clearAccountData.',
    );
    expect(dataOf('b2'), kept);
  });
}
