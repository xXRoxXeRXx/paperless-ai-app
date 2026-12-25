import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/connection/account_work.dart';
import 'package:paperless_ai/features/documents/data/document_update.dart';
import 'package:paperless_ai/features/documents/presentation/document_detail_controller.dart';
import 'package:paperless_ai/features/documents/presentation/document_editor.dart';
import 'package:paperless_ai/features/documents/presentation/document_list_controller.dart';
import 'package:paperless_ai/features/documents/presentation/document_multiselect.dart';

import '../../support/account_switch.dart';
import '../../support/fake_instance.dart';

void main() {
  const edit = DocumentBulkEdit(addTags: ['Invoice']);
  late AccountSwitchTest device;

  setUp(() async {
    device = await AccountSwitchTest.start(
      FakeInstance()
        ..documents = const [
          FakeDocument(1, title: 'Contract'),
          FakeDocument(2, title: 'Receipt'),
        ],
    );
    device
      ..show(documentListProvider)
      ..show(documentDetailProvider(1))
      ..show(documentMultiselectProvider);
    await device.settle();
  });

  DocumentMultiselectController multiselect() =>
      device.container.read(documentMultiselectProvider.notifier);

  Set<int> selected() =>
      device.container.read(documentMultiselectProvider).selectedIds;

  test('a bulk edit answered after the switch changes neither the selection '
      'nor the views of the other Account', () async {
    final answer = device.hold('POST', '/api/documents/bulk');
    multiselect().selectAll([1, 2]);
    final pending = multiselect().editSelected(edit);
    await pumpEventQueue();
    await device.switchTo('b2');
    multiselect().selectAll([2]);

    await device.expectNothingLoaded(() async {
      answer.complete();
      expect(await pending, isNull);
    });

    expect(selected(), {2});
  });

  test('a bulk edit that fails because of the switch does not bring its '
      'selection into the other Account, and is no error', () async {
    final answer = device.hold('POST', '/api/documents/bulk');
    multiselect().selectAll([1, 2]);
    final pending = multiselect().editSelected(edit);
    await pumpEventQueue();
    await device.switchTo('b2');

    await device.expectNothingLoaded(() async {
      answer.completeError(closedConnection());
      expect(await pending, isNull);
    });

    expect(selected(), isEmpty);
  });

  test('a bulk edit that fails in the same Account keeps the selection and '
      'throws', () async {
    device.instance.failRequest = (r) => r.method == 'POST' ? 500 : null;
    multiselect().selectAll([1, 2]);

    await expectLater(multiselect().editSelected(edit), throwsA(anything));

    expect(selected(), {1, 2});
  });

  test('editing one Document refreshes no view of the other Account', () async {
    final update = DocumentUpdate(title: 'New', created: DateTime(2026));
    var answer = device.hold('PATCH', '/api/documents/1');
    var pending = device.container
        .read(documentEditorProvider)
        .update(1, update);
    await pumpEventQueue();
    await device.switchTo('b2');
    await device.expectNothingLoaded(() async {
      answer.complete();
      await pending;
    });

    answer = device.hold('PATCH', '/api/documents/1');
    pending = device.container.read(documentEditorProvider).update(1, update);
    final cutOff = expectLater(pending, throwsA(isA<AccountChanged>()));
    await pumpEventQueue();
    await device.switchTo('a1');
    await device.expectNothingLoaded(() async {
      answer.completeError(closedConnection());
      await cutOff;
    });
  });
}
