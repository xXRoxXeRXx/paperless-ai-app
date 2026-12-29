import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderBase;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show VoidCallback;
import 'package:paperless_ai/app/app_messenger.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/account.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/pinned_documents/pinned_documents_store.dart';
import 'package:paperless_ai/features/chat/data/chat_message.dart';
import 'package:paperless_ai/features/chat/data/saved_chat.dart';
import 'package:paperless_ai/features/documents/data/document_binary_cache.dart';
import 'package:paperless_ai/features/documents/data/document_pages_repository.dart';
import 'package:paperless_ai/features/documents/presentation/document_list_controller.dart';
import 'package:paperless_ai/features/documents/presentation/document_merge_controller.dart';
import 'package:paperless_ai/features/documents/presentation/document_page_edit_controller.dart';
import 'package:paperless_ai/features/documents/presentation/page_task_following.dart';
import 'package:paperless_ai/features/documents/presentation/pinned_documents_controller.dart';
import 'package:paperless_ai/l10n/generated/app_localizations.dart';

import '../../support/fake_account_stores.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/fake_pinned_documents_store.dart';
import '../../support/test_container.dart';

const _otherToken = 'fedcba9876543210fedcba9876543210fedcba98';

const _a1 = (account: 'a1', id: 1);

final _editedFile = Uint8List.fromList('%PDF-1.4 edited'.codeUnits);
final _file = Uint8List.fromList('%PDF-1.4 kept'.codeUnits);

/// Counts the messages instead of showing them.
class _RecordingMessenger extends AppMessenger {
  int shown = 0;

  @override
  void show(
    String Function(AppLocalizations l10n) message, {
    String Function(AppLocalizations l10n)? actionLabel,
    VoidCallback? onAction,
    bool waitForCurrent = false,
  }) => shown++;
}

/// A store whose next [save] waits for [saving].
class _SlowPinnedDocumentsStore extends FakePinnedDocumentsStore {
  final saving = Completer<void>();

  @override
  Future<void> save(
    PinnedDocument entry, {
    Uint8List? fileBytes,
    Uint8List? thumbnailBytes,
  }) async {
    await saving.future;
    await super.save(
      entry,
      fileBytes: fileBytes,
      thumbnailBytes: thumbnailBytes,
    );
  }
}

/// Document 1 is pinned in both Accounts; a task of the Paperless-ngx
/// Instance is followed while the user switches from a1 to b2.
void main() {
  late FakeNgxInstance instance;
  late FakeAccountStores stores;
  late _RecordingMessenger messenger;
  late ProviderContainer container;

  Account account(String id, String token) => Account(
    id: id,
    credentials: Credentials(
      url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
      apiKey: token,
      instanceType: InstanceType.paperlessNgx,
    ),
    username: id,
  );

  PinnedDocument pin(String title) => PinnedDocument(
    documentId: 1,
    title: title,
    pinnedAt: DateTime.utc(2026, 12, 1),
  );

  setUp(() async {
    instance =
        FakeNgxInstance(
            version: '3.0.0',
            apiVersions: {9, 10},
            users: const [
              FakeNgxInstance.defaultUser,
              FakeNgxUser(
                id: 4,
                username: 'bob',
                password: 'secret',
                token: _otherToken,
              ),
            ],
          )
          ..documents = [
            FakeNgxDocument(id: 1, title: 'Scan', pageCount: 2, owner: 3),
            FakeNgxDocument(id: 2, title: 'Letter', owner: 3),
          ];
    stores = FakeAccountStores();
    for (final id in ['a1', 'b2']) {
      stores.pinnedDocumentsOf(id)
        ..entries[1] = pin('Pinned in $id')
        ..files[1] = _file;
      stores.cacheOf(id).entries[DocumentBinaryCache.fileKey(1)] = _file;
    }
    messenger = _RecordingMessenger();
    container = testContainer(
      httpAdapter: instance,
      store: FakeCredentialStore()
        ..accounts = AccountList(
          accounts: [
            account('a1', FakeNgxInstance.validToken),
            account('b2', _otherToken),
          ],
          activeId: 'a1',
        ),
      accountStores: stores,
      overrides: [
        appMessengerProvider.overrideWithValue(messenger),
        pageEditCheckIntervalProvider.overrideWithValue(
          const Duration(milliseconds: 5),
        ),
        pageEditLostCheckIntervalProvider.overrideWithValue(
          const Duration(milliseconds: 5),
        ),
      ],
    );
    await container.read(connectionControllerProvider.future);
    await container.read(pinnedDocumentsProvider.future);
  });

  Future<void> switchAccount() async {
    await container
        .read(connectionControllerProvider.notifier)
        .switchAccount('b2');
    await container.read(pinnedDocumentsProvider.future);
    container.listen(documentListProvider, (_, _) {});
    await container.read(documentListProvider.future);
  }

  Future<void> until(bool Function() done) async {
    for (var i = 0; !done(); i++) {
      if (i == 1000) fail('Still followed');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  void expectOtherAccountUntouched() {
    expect(messenger.shown, 0);
    expect(stores.pinnedDocumentsOf('b2').files[1], _file);
    expect(stores.cacheOf('b2').entries[DocumentBinaryCache.fileKey(1)], _file);
    expect(
      container.read(pinnedDocumentsProvider).value!.single.title,
      'Pinned in b2',
    );
    expect(
      container.read(documentListProvider).value!.items.map((row) => row.id),
      unorderedEquals([1, 2]),
    );
  }

  Future<void> switchBack() async {
    await container
        .read(connectionControllerProvider.notifier)
        .switchAccount('a1');
    await container.read(pinnedDocumentsProvider.future);
  }

  /// Longer than several checks.
  Future<void> letChecksRun() =>
      Future<void>.delayed(const Duration(milliseconds: 100));

  /// The checks of the task sent so far.
  int checks() =>
      instance.requests.where((r) => r.path.endsWith('/api/tasks/')).length;

  /// Follows [task], switches the Account, ends the task there, and
  /// switches back.
  Future<void> endWhileAway(String task, bool Function() idle) async {
    await switchAccount();
    instance.finishTask(task);
    await letChecksRun();
    final before = checks();
    await letChecksRun();
    expect(checks(), before);
    expectOtherAccountUntouched();

    await switchBack();
    await until(idle);
    expect(messenger.shown, 1);
  }

  Future<void> edit() async {
    container.listen(documentPageEditProvider(_a1), (_, _) {});
    expect(
      await container.read(documentPageEditProvider(_a1).notifier).save(const [
        PageEdit(1, rotate: 90),
      ]),
      isA<PageEditSaveQueued>(),
    );
  }

  bool editIdle() =>
      container.read(documentPageEditProvider(_a1)) == PageEditPhase.idle;

  test('a page edit that ends after an Account switch leaves the other '
      'Account alone and shows once the user returns', () async {
    await edit();
    instance.files[1] = _editedFile;
    await endWhileAway('edit-1', editIdle);

    expect(stores.pinnedDocumentsOf('a1').files[1], _editedFile);
    expect(
      stores.cacheOf('a1').entries[DocumentBinaryCache.fileKey(1)],
      _editedFile,
    );
    expect(stores.pinnedDocumentsOf('b2').files[1], _file);
  });

  test('a page edit still running when the user returns is followed to its '
      'end', () async {
    await edit();
    await switchAccount();
    await letChecksRun();
    // The other Account may edit its Document with the same id.
    expect(
      container.read(documentPageEditProvider((account: 'b2', id: 1))),
      PageEditPhase.idle,
    );
    await switchBack();
    await letChecksRun();
    expect(editIdle(), isFalse);
    expect(messenger.shown, 0);

    instance.files[1] = _editedFile;
    instance.finishTask('edit-1');
    await until(editIdle);
    expect(messenger.shown, 1);
    expect(stores.pinnedDocumentsOf('a1').files[1], _editedFile);
  });

  test(
    'a page edit nobody watches is still followed when the user returns',
    () async {
      await container.read(documentPageEditProvider(_a1).notifier).save(const [
        PageEdit(1, rotate: 90),
      ]);
      await switchAccount();
      instance.files[1] = _editedFile;
      instance.finishTask('edit-1');
      await letChecksRun();
      expectOtherAccountUntouched();

      await switchBack();
      await until(() => messenger.shown == 1);
      expect(stores.pinnedDocumentsOf('a1').files[1], _editedFile);
    },
  );

  test('a split that ends after an Account switch leaves the other Account '
      'alone', () async {
    container.listen(documentPageEditProvider(_a1), (_, _) {});
    expect(
      await container.read(documentPageEditProvider(_a1).notifier).split(const [
        [PageEdit(1)],
        [PageEdit(2)],
      ], deleteOriginal: true),
      isA<PageSplitProcessing>(),
    );
    await endWhileAway('edit-1', editIdle);
  });

  test('a merge that ends after an Account switch leaves the other Account '
      'alone', () async {
    container.listen(documentMergeProvider('a1'), (_, _) {});
    expect(
      await container.read(documentMergeProvider('a1').notifier).merge([
        1,
        2,
      ], deleteOriginals: true),
      isA<MergeProcessing>(),
    );
    await endWhileAway(
      'merge-1',
      () => !container.read(documentMergeProvider('a1')),
    );
  });

  group('the originals of a split or merge', () {
    setUp(() {
      for (final id in ['a1', 'b2']) {
        final chat = SavedChat(
          key: DocumentChatKey(1),
          updatedAt: DateTime(2026, 12),
          messages: const [ChatMessage.question('What is this?')],
        );
        stores.historyOf(id).records[chat.key.id] = chat.encode();
      }
    });

    void expectOnDevice(String account, {required bool kept}) {
      final matcher = kept ? isNotEmpty : isEmpty;
      expect(stores.pinnedDocumentsOf(account).entries, matcher);
      expect(stores.pinnedDocumentsOf(account).files, matcher);
      expect(stores.historyOf(account).records, matcher);
    }

    Future<void> split() async {
      await container.read(documentPageEditProvider(_a1).notifier).split(const [
        [PageEdit(1)],
        [PageEdit(2)],
      ], deleteOriginal: true);
    }

    Future<void> merge() async {
      await container.read(documentMergeProvider('a1').notifier).merge([
        1,
        2,
      ], deleteOriginals: true);
    }

    /// The Instance stored the new Documents and trashes Document 1.
    void trashOriginal() {
      instance.trashed.add(instance.documents.firstWhere((d) => d.id == 1));
      instance.documents = [
        for (final d in instance.documents)
          if (d.id != 1) d,
      ];
    }

    for (final (name, start, task) in [
      ('split', split, 'edit-1'),
      ('merge', merge, 'merge-1'),
    ]) {
      test('$name: stay on the device until the Instance trashed them, also '
          'once the task is done', () async {
        await start();
        await letChecksRun();
        expectOnDevice('a1', kept: true);

        instance.finishTask(task);
        await until(() => messenger.shown == 1);
        await pumpEventQueue();
        expectOnDevice('a1', kept: true);

        trashOriginal();
        await until(() => stores.pinnedDocumentsOf('a1').entries.isEmpty);
        expectOnDevice('a1', kept: false);
        expectOnDevice('b2', kept: true);
      });

      test('$name: a 404 that may come from a proxy removes nothing', () async {
        await start();
        instance
          ..finishTask(task)
          ..failRequest = (_) => 404;
        await letChecksRun();
        expectOnDevice('a1', kept: true);

        trashOriginal();
        instance.failRequest = null;
        await until(() => stores.pinnedDocumentsOf('a1').entries.isEmpty);
        expectOnDevice('a1', kept: false);
      });

      test('$name: stay on the device when it failed', () async {
        await start();
        instance.finishTask(task, status: 'FAILURE');
        await until(() => messenger.shown == 1);
        await letChecksRun();
        expectOnDevice('a1', kept: true);
      });

      test('$name: trashed while another Account is active, they are cleaned '
          'up once the user returns', () async {
        await start();
        await switchAccount();
        trashOriginal();
        instance.finishTask(task);
        await letChecksRun();
        expectOnDevice('a1', kept: true);
        expectOnDevice('b2', kept: true);

        await switchBack();
        await until(() => stores.pinnedDocumentsOf('a1').entries.isEmpty);
        expectOnDevice('a1', kept: false);
        expectOnDevice('b2', kept: true);
      });

      test('$name: queued without a task, they stay until the Instance '
          'trashed them', () async {
        // Paperless-ngx 2.x answers before it trashes the original.
        instance.withoutTaskId = true;
        await start();
        await letChecksRun();
        expectOnDevice('a1', kept: true);

        trashOriginal();
        await until(() => stores.pinnedDocumentsOf('a1').entries.isEmpty);
        expectOnDevice('a1', kept: false);
        expectOnDevice('b2', kept: true);
      });
    }
  });

  /// Signs out of a1 after the app waited for it in b2, and expects that
  /// [following] is not kept any more and nothing is told.
  Future<void> signOutAfterWaiting(
    ProviderBase<Object?> following,
    String task,
  ) async {
    await switchAccount();
    await letChecksRun();
    expect(container.read(following.exists), isTrue);

    await switchBack();
    await container.read(connectionControllerProvider.notifier).disconnect();
    await container.read(pinnedDocumentsProvider.future);
    instance.finishTask(task);
    await until(() => !container.read(following.exists));
    expectOtherAccountUntouched();
  }

  test('a page edit is no longer followed once its Account is signed '
      'out', () async {
    await container.read(documentPageEditProvider(_a1).notifier).save(const [
      PageEdit(1, rotate: 90),
    ]);
    await signOutAfterWaiting(documentPageEditProvider(_a1), 'edit-1');
  });

  test(
    'a split is no longer followed once its Account is signed out',
    () async {
      await container.read(documentPageEditProvider(_a1).notifier).split(const [
        [PageEdit(1)],
        [PageEdit(2)],
      ], deleteOriginal: true);
      await signOutAfterWaiting(documentPageEditProvider(_a1), 'edit-1');
    },
  );

  test(
    'a merge is no longer followed once its Account is signed out',
    () async {
      await container.read(documentMergeProvider('a1').notifier).merge([
        1,
        2,
      ], deleteOriginals: true);
      await signOutAfterWaiting(documentMergeProvider('a1'), 'merge-1');
    },
  );

  group('untilAccountActive', () {
    late Ref ref;

    setUp(() {
      final probe = Provider<Ref>((ref) => ref);
      ref = container.read(probe);
    });

    ConnectionController connection() =>
        container.read(connectionControllerProvider.notifier);

    test('waits while another Account is active', () async {
      await switchAccount();
      bool? result;
      unawaited(untilAccountActive(ref, 'a1').then((r) => result = r));
      await pumpEventQueue();
      expect(result, isNull);

      await switchBack();
      await pumpEventQueue();
      expect(result, isTrue);
    });

    test('ends when the Account is signed out meanwhile', () async {
      await switchAccount();
      final waiting = untilAccountActive(ref, 'a1');
      final b2 = account('b2', _otherToken);
      connection().state = AsyncData(Connected(account: b2, accounts: [b2]));
      expect(await waiting, isFalse);
    });

    test('ends at once when the Account is signed out already', () async {
      await connection().disconnect();
      expect(await untilAccountActive(ref, 'a1'), isFalse);
    });

    test('ends when the last Account is signed out, also one from before '
        'there were several', () async {
      connection().state = const AsyncData(Disconnected());
      expect(await untilAccountActive(ref, Account.legacyId), isFalse);
    });
  });

  test('without an Account switch the end of a page edit is told and '
      'reaches the offline copy', () async {
    container.listen(documentPageEditProvider(_a1), (_, _) {});
    await container.read(documentPageEditProvider(_a1).notifier).save(const [
      PageEdit(1, rotate: 90),
    ]);
    instance.files[1] = _editedFile;
    instance.finishTask('edit-1');
    await until(
      () => container.read(documentPageEditProvider(_a1)) == PageEditPhase.idle,
    );

    expect(messenger.shown, 1);
    expect(stores.pinnedDocumentsOf('a1').files[1], _editedFile);
  });

  test('an offline copy stored while the Account is switched does not show '
      'the pins of the Account left', () async {
    final slow = _SlowPinnedDocumentsStore();
    stores.pinnedDocuments['a1'] = slow;
    container.invalidate(pinnedDocumentsStoreForAccountProvider('a1'));
    await container.read(pinnedDocumentsProvider.future);
    final pinning = container
        .read(pinnedDocumentsProvider.notifier)
        .pin(1, title: 'Pinned in a1', fileBytes: _file);
    await pumpEventQueue();

    await switchAccount();
    slow.saving.complete();
    expect(await pinning, PinOutcome.pinned);

    expect(slow.entries[1]!.title, 'Pinned in a1');
    expectOtherAccountUntouched();
  });
}
