import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/pinned_documents/pinned_documents_store.dart';
import 'package:paperless_ai/features/documents/data/document_binary_cache.dart';
import 'package:paperless_ai/features/documents/data/document_pages_repository.dart';
import 'package:paperless_ai/features/documents/presentation/document_page_edit_controller.dart';
import 'package:paperless_ai/features/documents/presentation/page_task_following.dart';
import 'package:paperless_ai/features/documents/presentation/pinned_documents_controller.dart';

import '../../support/fake_account_stores.dart';
import '../../support/fake_app_log_store.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_pinned_documents_store.dart';
import '../../support/test_container.dart';

final _oldFile = Uint8List.fromList('%PDF-1.4 old'.codeUnits);
final _newFile = Uint8List.fromList('%PDF-1.4 new'.codeUnits);

void _pin(FakePinnedDocumentsStore store) {
  store.entries[1] = PinnedDocument(
    documentId: 1,
    title: 'Scan',
    pinnedAt: DateTime.utc(2026, 12, 1),
  );
  store.files[1] = _oldFile;
}

void main() {
  late FakeInstance instance;
  late FakeAccountStores stores;
  late ProviderContainer container;
  late FakeAppLogStore logs;

  FakePinnedDocumentsStore pinned(String account) =>
      stores.pinnedDocumentsOf(account);

  /// Long enough for several checks of [pageEditLostCheckIntervalProvider].
  Future<void> letChecksRun() =>
      Future<void>.delayed(const Duration(milliseconds: 100));

  setUp(() async {
    instance =
        FakeInstance(
            version: '4.8.2',
            keys: {
              FakeInstance.validKey: const FakeApiKey(),
              fakeBobApiKey: const FakeApiKey(),
            },
          )
          ..documents = const [FakeDocument(1, title: 'Scan', pageCount: 3)]
          ..currentVersions = {1: 4};
    instance.files[1] = _oldFile;
    stores = FakeAccountStores();
    logs = FakeAppLogStore();
    _pin(pinned('a1'));
    _pin(pinned('b2'));
    stores.cacheOf('a1').entries[DocumentBinaryCache.fileKey(1)] = _oldFile;
    container = testContainer(
      httpAdapter: instance,
      store: twoAccountsStore(),
      accountStores: stores,
      logs: logs,
      overrides: [
        pageEditLostCheckIntervalProvider.overrideWithValue(
          const Duration(milliseconds: 5),
        ),
      ],
    );
    await container.read(connectionControllerProvider.future);
    await container.read(pinnedDocumentsProvider.future);
  });

  DocumentPageEditController controller() =>
      container.read(documentPageEditProvider((account: 'a1', id: 1)).notifier);

  Future<PageEditSaveOutcome> save() =>
      controller().save(const [PageEdit(1, rotate: 90)], revision: '4');

  test('without a connection after a lost answer the file stays on the '
      'device', () async {
    instance.loseAnswer = (request) {
      if (!request.path.endsWith('/pages')) return null;
      instance.networkFailure = FakeNetworkFailure.unreachable;
      return FakeLostAnswer.connection;
    };

    expect(await save(), isA<PageEditSaveUnknown>());
    await letChecksRun();

    expect(pinned('a1').files[1], _oldFile);
    expect(
      stores.cacheOf('a1').entries[DocumentBinaryCache.fileKey(1)],
      _oldFile,
    );

    // Back online, the stored edit shows.
    instance
      ..files[1] = _newFile
      ..networkFailure = null;
    await letChecksRun();
    expect(pinned('a1').files[1], _newFile);
  });

  test(
    'an edit stored only after the timeout still reaches the device',
    () async {
      // The Instance is still working: nothing changed yet.
      instance.loseAnswer = (request) {
        if (!request.path.endsWith('/pages')) return null;
        instance.currentVersions[1] = 4;
        return FakeLostAnswer.timeout;
      };

      expect(await save(), isA<PageEditSaveUnknown>());
      await letChecksRun();
      expect(pinned('a1').files[1], _oldFile);

      instance
        ..files[1] = _newFile
        ..currentVersions[1] = 5;
      await letChecksRun();
      expect(pinned('a1').files[1], _newFile);
      expect(
        stores.cacheOf('a1').entries[DocumentBinaryCache.fileKey(1)],
        _newFile,
      );
    },
  );

  test('switching the Account during an Undo leaves the offline copies of '
      'the other Account alone', () async {
    final answer = Completer<void>();
    instance.holdRequest = (request) =>
        request.path.endsWith('/activate') ? answer.future : null;
    final undo = controller().undo(const PageEditStored(previousVersion: 3));
    await pumpEventQueue();
    await container
        .read(connectionControllerProvider.notifier)
        .switchAccount('b2');
    await container.read(pinnedDocumentsProvider.future);
    instance.files[1] = _newFile;
    instance.failRequest = (request) =>
        request.path.endsWith('/file') ? 500 : null;
    answer.completeError(
      StateError('Connection closed: the Account was switched'),
    );

    expect(await undo, PageEditUndoOutcome.unknown);
    await letChecksRun();
    expect(pinned('b2').files[1], _oldFile);
  });

  test(
    'Undo after an Account switch asks nothing of the other Account',
    () async {
      final a1 = controller();
      await container
          .read(connectionControllerProvider.notifier)
          .switchAccount('b2');
      var asked = false;
      instance.holdRequest = (request) {
        asked = asked || request.path.endsWith('/activate');
        return null;
      };

      expect(
        await a1.undo(const PageEditStored(previousVersion: 3)),
        PageEditUndoOutcome.failed,
      );
      expect(asked, isFalse);
    },
  );

  group('on Paperless-AI the original of a split', () {
    Future<PageSplitOutcome> split({required bool deleteOriginal}) =>
        controller().split(const [
          [PageEdit(1)],
          [PageEdit(2)],
        ], deleteOriginal: deleteOriginal);

    test('loses its pin at once when trashed', () async {
      expect(await split(deleteOriginal: true), isA<PageSplitDone>());
      expect(pinned('a1').entries, isEmpty);
      expect(pinned('a1').files, isEmpty);
      expect(pinned('b2').entries, isNotEmpty);
    });

    test('keeps its pin when kept or when the split failed', () async {
      expect(await split(deleteOriginal: false), isA<PageSplitDone>());
      instance.failRequest = (request) =>
          request.path.endsWith('/split') ? 500 : null;
      expect(await split(deleteOriginal: true), isNot(isA<PageSplitDone>()));
      await letChecksRun();
      expect(pinned('a1').entries, isNotEmpty);
    });

    test('loses its pin after a lost answer once found trashed', () async {
      instance.loseAnswer = (request) =>
          request.path.endsWith('/split') ? FakeLostAnswer.timeout : null;
      expect(await split(deleteOriginal: true), isA<PageSplitUnknown>());
      await letChecksRun();
      expect(pinned('a1').entries, isEmpty);
    });
  });

  group('a split that turns pages', () {
    Future<PageSplitOutcome> split({required bool deleteOriginal}) =>
        controller().split(
          const [
            [PageEdit(1, rotate: 90)],
            [PageEdit(2)],
          ],
          deleteOriginal: deleteOriginal,
          revision: '4',
        );

    test('without an answer to the turning was never asked for', () async {
      instance.loseAnswer = (request) =>
          request.path.endsWith('/pages') ? FakeLostAnswer.timeout : null;

      expect(await split(deleteOriginal: true), isA<PageSplitPagesUnknown>());
      expect(instance.splitRequests, isEmpty);
    });

    test('says when the original may have kept the turned pages', () async {
      instance
        ..loseAnswer = ((request) =>
            request.path.endsWith('/split') ? FakeLostAnswer.timeout : null)
        ..failRequest = (request) =>
            request.path.endsWith('/activate') ? 500 : null;

      expect(
        await split(deleteOriginal: false),
        isA<PageSplitUnknown>().having(
          (o) => o.originalMayHaveChanged,
          'originalMayHaveChanged',
          isTrue,
        ),
      );
    });

    test('an original already in the Trash has nothing to restore', () async {
      instance.loseAnswer = (request) =>
          request.path.endsWith('/split') ? FakeLostAnswer.timeout : null;

      expect(
        await split(deleteOriginal: true),
        isA<PageSplitUnknown>().having(
          (o) => o.originalMayHaveChanged,
          'originalMayHaveChanged',
          isFalse,
        ),
      );
      await letChecksRun();
    });
  });

  group('when the device cannot remove the cached file', () {
    final provider = documentPageEditProvider((account: 'a1', id: 1));

    setUp(() {
      stores.cacheOf('a1').removeError = const FileSystemException(
        'Read-only file system',
      );
    });

    /// The failure is logged, the Document can be edited again and nothing
    /// keeps the controller.
    Future<void> expectReleased() async {
      expect(container.read(provider), PageEditPhase.idle);
      await pumpEventQueue();
      expect(
        logs.entries.map((entry) => entry.message),
        contains('Failed to show the edited pages'),
      );
      expect(container.read(provider.exists), isFalse);
    }

    Future<PageSplitOutcome> split() => controller().split(const [
      [PageEdit(1, rotate: 90)],
      [PageEdit(2)],
    ], deleteOriginal: false);

    test('save tells that the pages are stored, and the offline copy holds '
        'them', () async {
      instance.files[1] = _newFile;
      expect(await save(), isA<PageEditSaveStored>());
      expect(pinned('a1').files[1], _newFile);
      expect(pinned('b2').files[1], _oldFile);
      await expectReleased();
    });

    test('the offline copy is dropped when the file cannot be read', () async {
      instance.failRequest = (request) =>
          request.path.endsWith('/file') ? 500 : null;
      expect(await save(), isA<PageEditSaveStored>());
      expect(pinned('a1').files[1], isNull);
      expect(pinned('a1').entries, isNotEmpty);
      await expectReleased();
    });

    test('split tells that the Document is split', () async {
      // The original keeps the turned pages.
      instance.failRequest = (request) =>
          request.path.endsWith('/activate') ? 500 : null;

      instance.files[1] = _newFile;
      expect(await split(), isA<PageSplitDone>());
      expect(pinned('a1').files[1], _newFile);
      await expectReleased();
    });

    test('a failed split tells the failure of the Instance', () async {
      instance.failRequest = (request) =>
          request.path.endsWith('/split') || request.path.endsWith('/activate')
          ? 500
          : null;

      expect(
        await split(),
        isA<PageSplitFailed>().having(
          (outcome) => outcome.error,
          'error',
          isNot(isA<FileSystemException>()),
        ),
      );
      await expectReleased();
    });

    test('Undo tells that the edit is undone', () async {
      instance.files[1] = _newFile;
      expect(
        await controller().undo(const PageEditStored(previousVersion: 3)),
        PageEditUndoOutcome.undone,
      );
      expect(pinned('a1').files[1], _newFile);
      await expectReleased();
    });

    test('watching after a lost answer goes on', () async {
      instance.loseAnswer = (request) =>
          request.path.endsWith('/pages') ? FakeLostAnswer.timeout : null;

      expect(await save(), isA<PageEditSaveUnknown>());
      await letChecksRun();
      expect(
        logs.entries.map((entry) => entry.message),
        contains('Failed to show the edited pages'),
      );

      // The next version shows once the storage works again.
      stores.cacheOf('a1').removeError = null;
      instance
        ..files[1] = _newFile
        ..currentVersions[1] = 9;
      await letChecksRun();
      expect(pinned('a1').files[1], _newFile);
    });
  });
}
