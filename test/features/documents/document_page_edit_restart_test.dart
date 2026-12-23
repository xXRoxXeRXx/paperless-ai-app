import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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

import '../../support/fake_account_stores.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/fake_preference_store.dart';
import '../../support/test_container.dart';

const _document = (account: 'a1', id: 1);

final _oldFile = Uint8List.fromList('%PDF-1.4 old'.codeUnits);
final _newFile = Uint8List.fromList('%PDF-1.4 new'.codeUnits);

/// The app is closed while a Paperless-ngx Instance still processes the
/// edited pages of the pinned Document 1.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeNgxInstance instance;
  late FakeAccountStores stores;
  late FakePreferenceStore preferences;
  late FakeCredentialStore credentials;

  /// Starts the app on what the device kept.
  Future<ProviderContainer> start() async {
    final container = testContainer(
      httpAdapter: instance,
      store: credentials,
      accountStores: stores,
      preferences: preferences,
      overrides: [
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
    expect(await pending(), const [
      PendingPageEdit(documentId: 1, taskId: 'edit-1'),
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

  test('without a connection the offline copy stays, and the next start '
      'follows the edit again', () async {
    prepare(v3: true);
    await editAndClose();
    instance
      ..files[1] = _newFile
      ..finishTask('edit-1')
      ..networkFailure = FakeNetworkFailure.unreachable;

    final offline = await start();
    final phases = <PageEditPhase>[];
    offline.listen(
      documentPageEditProvider(_document),
      (_, phase) => phases.add(phase),
    );
    for (var i = 0; phases.lastOrNull != PageEditPhase.idle; i++) {
      if (i == 2000) fail('Still followed');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(stores.pinnedDocumentsOf('a1').files[1], _oldFile);
    offline.listen(documentFileProvider(1), (_, _) {});
    expect(
      (await offline.read(documentFileProvider(1).future)).bytes,
      _oldFile,
    );
    expect(await pending(), hasLength(1));
    offline.dispose();

    instance.networkFailure = null;
    final online = await start();
    await untilNothingPending();
    await expectNewFile(online);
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
