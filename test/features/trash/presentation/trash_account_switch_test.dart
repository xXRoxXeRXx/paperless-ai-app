import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/pinned_documents/pinned_documents_store.dart';
import 'package:paperless_ai/features/chat/data/chat_message.dart';
import 'package:paperless_ai/features/chat/data/saved_chat.dart';
import 'package:paperless_ai/features/documents/presentation/document_list_controller.dart';
import 'package:paperless_ai/features/trash/presentation/trash_controller.dart';

import '../../../support/account_switch.dart';
import '../../../support/fake_instance.dart';

void main() {
  const trashed = [
    FakeTrashedDocument(FakeDocument(10, title: 'Invoice'), deletedAt: 2000),
    FakeTrashedDocument(FakeDocument(11, title: 'Contract'), deletedAt: 1000),
  ];
  late AccountSwitchTest device;

  setUp(() async {
    device = await AccountSwitchTest.start(
      FakeInstance()..trashedDocuments = trashed,
    );
    for (final account in ['a1', 'b2']) {
      final chat = SavedChat(
        key: DocumentChatKey(10),
        updatedAt: DateTime(2026, 12),
        messages: const [ChatMessage.question('What is this?')],
      );
      device.stores.historyOf(account).records[chat.key.id] = chat.encode();
      device.stores.pinnedDocumentsOf(account).entries[10] = PinnedDocument(
        documentId: 10,
        title: 'Invoice',
        pinnedAt: DateTime.utc(2026, 12),
      );
    }
    device
      ..show(trashProvider)
      ..show(trashMultiselectProvider)
      ..show(documentListProvider);
    await device.settle();
  });

  TrashController trash() => device.container.read(trashProvider.notifier);
  TrashMultiselectController multiselect() =>
      device.container.read(trashMultiselectProvider.notifier);

  /// Both Documents are in the Trash of the other Account, too.
  Future<void> switchToBob() async {
    await pumpEventQueue();
    device.instance.trashedDocuments = trashed;
    await device.switchTo('b2');
    multiselect().selectAll([10]);
  }

  void expectBobUntouched() {
    expect(device.container.read(trashProvider).value!.items.map((d) => d.id), [
      10,
      11,
    ]);
    final selection = device.container.read(trashMultiselectProvider);
    expect(selection.selectedIds, {10});
    expect(selection.isBusy, isFalse);
    expect(device.stores.historyOf('b2').records, contains('document-10'));
    expect(device.stores.pinnedDocumentsOf('b2').entries, contains(10));
  }

  test('a purge confirmed after the switch deletes the Document Chat and '
      'pin in its own Account only', () async {
    final answer = device.hold('POST', '/api/trash/purge');
    final pending = trash().purge([10]);
    await switchToBob();

    await device.expectNothingLoaded(() async {
      answer.complete();
      expect(await pending, isA<TrashActionCutOff>());
    });

    expectBobUntouched();
    expect(device.stores.historyOf('a1').records, isEmpty);
    expect(device.stores.pinnedDocumentsOf('a1').entries, isEmpty);
  });

  test('emptying the Trash and restoring leave the other Account '
      'alone', () async {
    final purged = device.hold('POST', '/api/trash/purge');
    final emptying = trash().emptyTrash([10, 11]);
    await switchToBob();
    await device.expectNothingLoaded(() async {
      purged.complete();
      await emptying;
    });
    expectBobUntouched();

    await device.switchTo('a1');
    device.instance.trashedDocuments = trashed;
    final restored = device.hold('POST', '/api/documents/bulk');
    final restoring = trash().restore([10]);
    await switchToBob();
    await device.expectNothingLoaded(() async {
      restored.complete();
      await restoring;
    });
    expectBobUntouched();
  });

  test('a multiselect action leaves the selection of the other Account '
      'alone', () async {
    for (final fails in [false, true]) {
      final answer = device.hold('POST', '/api/documents/bulk');
      multiselect().selectAll([10, 11]);
      final pending = multiselect().restoreSelected();
      await switchToBob();
      await device.expectNothingLoaded(() async {
        fails ? answer.completeError(closedConnection()) : answer.complete();
        expect(await pending, isNull);
      });
      expectBobUntouched();
      await device.switchTo('a1');
    }
  });

  test('a refresh cut off by the switch stays silent', () async {
    for (final fails in [false, true]) {
      device.instance.trashedDocuments = [trashed.first];
      final answer = device.hold('GET', '/api/trash');
      final pending = trash().refresh();
      await pumpEventQueue();
      device.instance.holdRequest = null;
      await switchToBob();
      await device.expectNothingLoaded(() async {
        fails ? answer.completeError(closedConnection()) : answer.complete();
        await pending;
      });
      expectBobUntouched();
      await device.switchTo('a1');
    }
  });
}
