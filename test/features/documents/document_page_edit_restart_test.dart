import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/app/app_messenger.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/account.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/page_edits/pending_page_edits_store.dart';
import 'package:paperless_ai/core/pinned_documents/pinned_documents_store.dart';
import 'package:paperless_ai/features/documents/data/document_binary_cache.dart';
import 'package:paperless_ai/features/documents/data/document_pages_repository.dart';
import 'package:paperless_ai/features/documents/presentation/document_detail_controller.dart';
import 'package:paperless_ai/features/documents/presentation/document_page_edit_controller.dart';
import 'package:paperless_ai/features/documents/presentation/document_list_controller.dart';
import 'package:paperless_ai/features/documents/presentation/page_task_following.dart';
import 'package:paperless_ai/l10n/generated/app_localizations.dart';

import '../../support/fake_account_stores.dart';
import '../../support/fake_app_lock.dart';
import '../../support/fake_app_log_store.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/fake_preference_store.dart';
import '../../support/test_container.dart';

const _document = (account: 'a1', id: 1);

final _oldFile = Uint8List.fromList('%PDF-1.4 old'.codeUnits);
final _newFile = Uint8List.fromList('%PDF-1.4 new'.codeUnits);

final _oldThumbnail = Uint8List.fromList('old page 1'.codeUnits);
final _newThumbnail = Uint8List.fromList('new page 1'.codeUnits);

final _l10n = lookupAppLocalizations(const Locale('en'));

/// Keeps the messages instead of showing them.
class _RecordingMessenger extends AppMessenger {
  final messages = <String>[];

  @override
  void show(
    String Function(AppLocalizations l10n) message, {
    String Function(AppLocalizations l10n)? actionLabel,
    void Function()? onAction,
    bool waitForCurrent = false,
  }) => messages.add(message(_l10n));
}

/// The app is closed while a Paperless-ngx Instance still processes the
/// edited pages of the pinned Document 1.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeNgxInstance instance;
  late FakeAccountStores stores;
  late FakePreferenceStore preferences;
  late FakeCredentialStore credentials;
  late DateTime now;
  late _RecordingMessenger messenger;
  late FakeAppLogStore logs;

  /// Starts the app on what the device kept.
  Future<ProviderContainer> start() async {
    final container = testContainer(
      httpAdapter: instance,
      store: credentials,
      accountStores: stores,
      preferences: preferences,
      logs: logs,
      clock: FakeClock()..now = now,
      overrides: [
        appMessengerProvider.overrideWithValue(messenger),
        pageEditCheckIntervalProvider.overrideWithValue(
          const Duration(milliseconds: 1),
        ),
      ],
    );
    await container.read(connectionControllerProvider.future);
    container.listen(pageEditResumeProvider, (_, _) {});
    return container;
  }

  void prepare({required bool v3}) {
    instance =
        FakeNgxInstance(
            version: v3 ? '3.0.0' : '2.18.0',
            apiVersions: v3 ? {9, 10} : null,
          )
          ..documents = [
            FakeNgxDocument(id: 1, title: 'Scan', pageCount: 2, owner: 3),
          ]
          ..files[1] = _oldFile;
    now = DateTime(2026, 12, 25, 10);
    messenger = _RecordingMessenger();
    logs = FakeAppLogStore();
    preferences = FakePreferenceStore();
    stores = FakeAccountStores();
    stores.pinnedDocumentsOf('a1')
      ..entries[1] = PinnedDocument(
        documentId: 1,
        title: 'Scan',
        pinnedAt: DateTime.utc(2026, 12, 1),
      )
      ..files[1] = _oldFile;
    stores.cacheOf('a1').entries[DocumentBinaryCache.fileKey(1)] = _oldFile;
    credentials = FakeCredentialStore()
      ..accounts = AccountList(
        accounts: [
          for (final id in ['a1', 'b2'])
            Account(
              id: id,
              credentials: Credentials(
                url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
                apiKey: FakeNgxInstance.validToken,
                instanceType: InstanceType.paperlessNgx,
              ),
              username: id,
            ),
        ],
        activeId: 'a1',
      );
  }

  Future<void> editAndClose() async {
    final container = await start();
    expect(
      await container.read(documentPageEditProvider(_document).notifier).save(
        const [PageEdit(1, rotate: 90)],
      ),
      isA<PageEditSaveQueued>(),
    );
    container.dispose();
  }

  Future<List<PendingPageEdit>> pending() =>
      PendingPageEditsStore(preferences, accountId: 'a1').read();

  Future<void> untilNothingPending() async {
    for (var i = 0; (await pending()).isNotEmpty; i++) {
      if (i == 1000) fail('Still followed');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  /// Starts the app and waits until it stops checking the edit.
  Future<ProviderContainer> startUntilChecksEnd() async {
    final container = await start();
    final phases = <PageEditPhase>[];
    container.listen(
      documentPageEditProvider(_document),
      (_, phase) => phases.add(phase),
    );
    for (var i = 0; phases.lastOrNull != PageEditPhase.idle; i++) {
      if (i == 2000) fail('Still followed');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    return container;
  }

  Future<void> expectNewFile(ProviderContainer container) async {
    expect(stores.pinnedDocumentsOf('a1').files[1], _newFile);
    container.listen(documentFileProvider(1), (_, _) {});
    expect(
      (await container.read(documentFileProvider(1).future)).bytes,
      _newFile,
    );
  }

  test('3.x: the edited file shows after the restart', () async {
    prepare(v3: true);
    await editAndClose();
    expect(await pending(), [
      PendingPageEdit(documentId: 1, taskId: 'edit-1', since: now),
    ]);

    final container = await start();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    // Still being processed: the Document cannot be edited again yet.
    expect(
      container.read(documentPageEditProvider(_document)),
      PageEditPhase.processing,
    );
    instance
      ..files[1] = _newFile
      ..finishTask('edit-1');
    await untilNothingPending();

    await expectNewFile(container);
  });

  test('2.x: an edit that ended while the app was closed shows', () async {
    prepare(v3: false);
    await editAndClose();
    instance
      ..files[1] = _newFile
      ..documents.single.archiveChecksum = 'made-again';

    final container = await start();
    await untilNothingPending();

    await expectNewFile(container);
  });

  for (final pinned in [true, false]) {
    test('2.x: an edit whose Document has no archived PDF any more shows, '
        '${pinned ? 'pinned' : 'not pinned'}', () async {
      prepare(v3: false);
      if (!pinned) {
        stores.pinnedDocumentsOf('a1')
          ..entries.clear()
          ..files.clear();
      }
      await editAndClose();
      instance.documents.single.hasArchive = false;
      // The download serves the edited original then.
      final original = FakeNgxInstance.originalBytes(instance.documents.single);

      final container = await startUntilChecksEnd();
      expect(await pending(), isEmpty);
      expect(messenger.messages, [_l10n.editPagesSaved]);
      expect(
        stores.pinnedDocumentsOf('a1').files[1],
        pinned ? original : isNull,
      );
      container.listen(documentFileProvider(1), (_, _) {});
      expect(
        (await container.read(documentFileProvider(1).future)).bytes,
        original,
      );
    });
  }

  test('2.x: with the same archive checksum after the last check, the file '
      'the Instance serves shows and the edit is followed again', () async {
    prepare(v3: false);
    await editAndClose();
    instance.files[1] = _newFile;

    final container = await startUntilChecksEnd();
    await expectNewFile(container);
    expect(await pending(), hasLength(1));
    expect(messenger.messages, [_l10n.editPagesStillProcessing]);
    container.dispose();

    instance.documents.single.archiveChecksum = 'made-again';
    await start();
    await untilNothingPending();
  });

  for (final cached in [true, false]) {
    test('2.x: the file served after the last check comes with its thumbnail, '
        'and the pin keeps its place, with the old file '
        '${cached ? 'cached' : 'only pinned'}', () async {
      prepare(v3: false);
      final pins = stores.pinnedDocumentsOf('a1')
        ..thumbnails[1] = _oldThumbnail;
      final pin = pins.entries[1];
      final cache = stores.cacheOf('a1').entries;
      cache[DocumentBinaryCache.thumbnailKey(1)] = _oldThumbnail;
      if (!cached) cache.remove(DocumentBinaryCache.fileKey(1));
      await editAndClose();
      instance
        ..files[1] = _newFile
        ..thumbnails[1] = _newThumbnail;

      final container = await startUntilChecksEnd();
      expect(pins.files[1], _newFile);
      expect(pins.thumbnails[1], _newThumbnail);
      expect(pins.entries[1], pin);
      container.listen(documentThumbnailProvider(1), (_, _) {});
      expect(
        await container.read(documentThumbnailProvider(1).future),
        _newThumbnail,
      );
    });
  }

  test('2.x: when the thumbnail cannot be read, the pin keeps none of the '
      'old page', () async {
    prepare(v3: false);
    final pins = stores.pinnedDocumentsOf('a1')..thumbnails[1] = _oldThumbnail;
    await editAndClose();
    instance
      ..files[1] = _newFile
      ..failRequest = (request) =>
          request.uri.path.endsWith('/thumb/') ? 500 : null;

    await startUntilChecksEnd();
    expect(pins.files[1], _newFile);
    expect(pins.thumbnails[1], isNull);
  });

  test('2.x: when the Instance still serves the file on the device, no view '
      'is refreshed', () async {
    prepare(v3: false);
    await editAndClose();
    final container = await start();
    var loads = 0;
    container.listen(documentFileProvider(1), (_, _) => loads++);
    await container.read(documentFileProvider(1).future);
    final before = loads;
    container.listen(documentPageEditProvider(_document), (_, _) {});
    for (var i = 0; messenger.messages.isEmpty; i++) {
      if (i == 2000) fail('Still followed');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(loads, before);
    expect(await pending(), hasLength(1));
  });

  test('2.x: an edit is followed on after switching the Account and back '
      'while the file is read', () async {
    prepare(v3: false);
    await editAndClose();
    final reading = Completer<void>();
    final answer = Completer<void>();
    instance.holdAnswer = (request) {
      if (!request.uri.path.endsWith('/download/')) return null;
      if (!reading.isCompleted) reading.complete();
      return answer.future;
    };
    final container = await start();
    await reading.future;
    final connection = container.read(connectionControllerProvider.notifier);
    await connection.switchAccount('b2');
    // Until the app took the switch in: the connection of a1 is closed.
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await connection.switchAccount('a1');
    await Future<void>.delayed(const Duration(milliseconds: 20));

    instance
      ..files[1] = _newFile
      ..documents.single.archiveChecksum = 'made-again'
      ..holdAnswer = null;
    answer.complete();
    await untilNothingPending();
    await expectNewFile(container);
  });

  test('2.x: when the file cannot be read after the last check, the one on '
      'the device and the offline copy stay', () async {
    prepare(v3: false);
    await editAndClose();
    instance
      ..files[1] = _newFile
      ..failRequest = (request) =>
          request.uri.path.endsWith('/download/') ? 500 : null;

    final container = await startUntilChecksEnd();
    expect(
      instance.requests.where((r) => r.uri.path.endsWith('/download/')),
      isNotEmpty,
    );
    expect(await pending(), hasLength(1));
    expect(stores.pinnedDocumentsOf('a1').files[1], _oldFile);
    container.listen(documentFileProvider(1), (_, _) {});
    expect(
      (await container.read(documentFileProvider(1).future)).bytes,
      _oldFile,
    );
  });

  test('3.x: an edit whose task still runs after the last check keeps the '
      'file on the device', () async {
    prepare(v3: true);
    await editAndClose();
    instance.files[1] = _newFile;

    await startUntilChecksEnd();
    expect(await pending(), hasLength(1));
    expect(stores.pinnedDocumentsOf('a1').files[1], _oldFile);
    expect(
      stores.cacheOf('a1').entries[DocumentBinaryCache.fileKey(1)],
      _oldFile,
    );
  });

  test('without a connection the offline copy stays, and the next start '
      'follows the edit again', () async {
    prepare(v3: true);
    await editAndClose();
    instance
      ..files[1] = _newFile
      ..finishTask('edit-1')
      ..networkFailure = FakeNetworkFailure.unreachable;

    final offline = await startUntilChecksEnd();
    expect(stores.pinnedDocumentsOf('a1').files[1], _oldFile);
    offline.listen(documentFileProvider(1), (_, _) {});
    expect(
      (await offline.read(documentFileProvider(1).future)).bytes,
      _oldFile,
    );
    expect(await pending(), hasLength(1));
    // The Instance never answered, so nothing is said about it.
    expect(messenger.messages, isEmpty);
    offline.dispose();

    instance.networkFailure = null;
    final online = await start();
    await untilNothingPending();
    await expectNewFile(online);
  });

  for (final v3 in [true, false]) {
    test('${v3 ? '3.x' : '2.x'}: an edit that outlasts the checks shows after '
        'a later start', () async {
      prepare(v3: v3);
      await editAndClose();

      final busy = await startUntilChecksEnd();
      expect(await pending(), hasLength(1));
      expect(stores.pinnedDocumentsOf('a1').files[1], _oldFile);
      expect(messenger.messages, [_l10n.editPagesStillProcessing]);
      busy.dispose();

      now = now.add(const Duration(days: 1));
      instance.files[1] = _newFile;
      if (v3) {
        instance.finishTask('edit-1');
      } else {
        instance.documents.single.archiveChecksum = 'made-again';
      }
      final container = await start();
      await untilNothingPending();
      await expectNewFile(container);
    });
  }

  test('an edit that outlasts the checks shows without a pin too', () async {
    prepare(v3: true);
    stores.pinnedDocumentsOf('a1')
      ..entries.clear()
      ..files.clear();
    await editAndClose();
    (await startUntilChecksEnd()).dispose();

    instance
      ..files[1] = _newFile
      ..finishTask('edit-1');
    final container = await start();
    await untilNothingPending();

    container.listen(documentFileProvider(1), (_, _) {});
    expect(
      (await container.read(documentFileProvider(1).future)).bytes,
      _newFile,
    );
  });

  group('giving up', () {
    test('an edit whose task is not listed is followed at first, and given '
        'up an hour after it was sent, showing the file as it is', () async {
      prepare(v3: true);
      await editAndClose();
      instance
        ..tasks.clear()
        ..files[1] = _newFile;
      (await startUntilChecksEnd()).dispose();
      expect(await pending(), hasLength(1));

      now = now.add(pageEditGiveUpUnlistedAfter);
      final container = await start();
      await untilNothingPending();
      await expectNewFile(container);
    });

    test('an edit the Instance never ends is given up after a week', () async {
      prepare(v3: true);
      await editAndClose();
      now = now.add(pageEditGiveUpAfter);
      await start();
      await untilNothingPending();
      expect(stores.pinnedDocumentsOf('a1').files[1], _oldFile);
    });

    test('an edit stored by an earlier version counts from its first '
        'start', () async {
      prepare(v3: true);
      await PendingPageEditsStore(
        preferences,
        accountId: 'a1',
      ).add(const PendingPageEdit(documentId: 1, taskId: 'gone'));
      (await startUntilChecksEnd()).dispose();
      expect((await pending()).single.since, now);

      now = now.add(pageEditGiveUpUnlistedAfter);
      await start();
      await untilNothingPending();
    });

    test('without a connection nothing is given up and the offline copy '
        'stays', () async {
      prepare(v3: true);
      await editAndClose();
      now = now.add(pageEditGiveUpAfter);
      instance.networkFailure = FakeNetworkFailure.unreachable;
      final container = await startUntilChecksEnd();

      expect(await pending(), hasLength(1));
      expect(messenger.messages, isEmpty);
      container.listen(documentFileProvider(1), (_, _) {});
      expect(
        (await container.read(documentFileProvider(1).future)).bytes,
        _oldFile,
      );
      expect(stores.pinnedDocumentsOf('a1').files[1], _oldFile);
    });

    for (final (name, fail) in <(String, void Function())>[
      (
        'a lost connection',
        () => instance.networkFailure = FakeNetworkFailure.unreachable,
      ),
      ('a timeout', () => instance.networkFailure = FakeNetworkFailure.timeout),
      ('a server error', () => instance.serverErrorStatus = 502),
    ]) {
      test('an old edit is checked again after $name and shows in the same '
          'session', () async {
        prepare(v3: true);
        await editAndClose();
        now = now.add(pageEditGiveUpAfter);
        instance
          ..files[1] = _newFile
          ..finishTask('edit-1')
          ..requests.clear();
        fail();

        final container = await start();
        int checks() => instance.requests
            .where((request) => request.uri.path == '/api/tasks/')
            .length;
        for (var i = 0; checks() < 2; i++) {
          if (i == 1000) throw TestFailure('Not checked again');
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
        expect(await pending(), hasLength(1));
        expect(stores.pinnedDocumentsOf('a1').files[1], _oldFile);

        instance
          ..networkFailure = null
          ..serverErrorStatus = null;
        await untilNothingPending();
        await expectNewFile(container);
      });
    }

    test('an edit whose checks keep failing is given up after a week, '
        'showing the file as it is', () async {
      prepare(v3: true);
      await editAndClose();
      instance
        ..files[1] = _newFile
        ..failRequest = (request) =>
            request.uri.path == '/api/tasks/' ? 500 : null;
      (await startUntilChecksEnd()).dispose();
      expect(await pending(), hasLength(1));

      now = now.add(pageEditGiveUpAfter);
      final container = await startUntilChecksEnd();
      expect(await pending(), isEmpty);
      expect(messenger.messages, isEmpty);
      await expectNewFile(container);
    });

    test('2.x: an edit of a Document deleted since is given up', () async {
      prepare(v3: false);
      await editAndClose();
      instance.documents = [];
      now = now.add(pageEditGiveUpUnlistedAfter);
      await start();
      await untilNothingPending();
    });
  });

  group('when the edited file cannot be shown on the device', () {
    const error = FileSystemException('No space left on device');

    void failPins(Object? error) =>
        stores.pinnedDocumentsOf('a1').writeError = error;

    for (final (name, fail, unreadable, logged)
        in <(String, void Function(Object?), bool, String)>[
          (
            'the offline copy cannot be replaced',
            failPins,
            false,
            'Failed to refresh the offline copy',
          ),
          (
            'the offline copy cannot be dropped',
            failPins,
            true,
            'Failed to refresh the offline copy',
          ),
          (
            'the cached file cannot be removed',
            (error) => stores.cacheOf('a1').removeError = error,
            false,
            'Failed to show the edited pages',
          ),
        ]) {
      for (final restarted in [false, true]) {
        test('as $name, the Document can be edited again and the next start '
            'follows the edit again, '
            '${restarted ? 'after a restart' : 'after saving'}', () async {
          prepare(v3: true);
          if (restarted) await editAndClose();
          final container = await start();
          final provider = documentPageEditProvider(_document);
          final shown = container.listen(provider, (_, _) {});
          if (!restarted) {
            await container.read(provider.notifier).save(const [
              PageEdit(1, rotate: 90),
            ]);
          }
          for (var i = 0; shown.read() != PageEditPhase.processing; i++) {
            if (i == 1000) throw TestFailure('Not followed');
            await Future<void>.delayed(const Duration(milliseconds: 1));
          }

          fail(error);
          instance
            ..files[1] = _newFile
            ..failRequest = unreadable
                ? (request) =>
                      request.uri.path.endsWith('/download/') ? 500 : null
                : null
            ..finishTask('edit-1');
          for (var i = 0; shown.read() != PageEditPhase.idle; i++) {
            if (i == 400) throw TestFailure('Still processing');
            await Future<void>.delayed(const Duration(milliseconds: 5));
          }

          expect(logs.entries.map((entry) => entry.message), contains(logged));
          expect(await pending(), hasLength(1));
          // The Instance did save the pages.
          expect(messenger.messages, [_l10n.editPagesSaved]);
          // Nothing keeps it once the Document is closed.
          shown.close();
          await Future<void>.delayed(const Duration(milliseconds: 20));
          expect(container.read(provider.exists), isFalse);
          container.dispose();

          fail(null);
          instance.failRequest = null;
          final next = await start();
          await untilNothingPending();
          await expectNewFile(next);
        });
      }

      for (final done in [true, false]) {
        test(
          'as $name, an edit ${done ? 'the Instance is done with' : 'whose '
                    'task never ends'} is given up after a week',
          () async {
            prepare(v3: true);
            await editAndClose();
            instance.files[1] = _newFile;
            if (done) instance.finishTask('edit-1');
            fail(error);

            now = now.add(pageEditGiveUpAfter);
            await startUntilChecksEnd();
            expect(await pending(), isEmpty);
            expect(messenger.messages, [if (done) _l10n.editPagesSaved]);
          },
        );
      }
    }
  });

  test(
    'an edit of another Account waits until the user switches to it',
    () async {
      prepare(v3: true);
      await editAndClose();
      instance
        ..files[1] = _newFile
        ..finishTask('edit-1');
      credentials.accounts = AccountList(
        accounts: credentials.accounts.accounts,
        activeId: 'b2',
      );

      final container = await start();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(await pending(), hasLength(1));
      expect(stores.pinnedDocumentsOf('a1').files[1], _oldFile);

      await container
          .read(connectionControllerProvider.notifier)
          .switchAccount('a1');
      await untilNothingPending();
      await expectNewFile(container);
    },
  );
}
