import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/connection/account_work.dart';
import 'package:paperless_ai/features/documents/presentation/document_detail_controller.dart';
import 'package:paperless_ai/features/documents/presentation/document_notes_controller.dart';

import '../../support/account_switch.dart';
import '../../support/fake_instance.dart';

void main() {
  Map<int, List<Map<String, Object?>>> notes() => {
    1: [
      {'id': 7, 'text': 'Paid', 'createdAt': 1000, 'canDelete': true},
    ],
  };
  late AccountSwitchTest device;

  setUp(() async {
    device = await AccountSwitchTest.start(
      FakeInstance()
        ..version = '4.8.1'
        ..documents = const [FakeDocument(1)]
        ..noteRecords = notes(),
    );
    device
      ..show(documentNotesProvider(1))
      ..show(documentDetailProvider(1));
    await device.settle();
  });

  DocumentNotesController controller() =>
      device.container.read(documentNotesProvider(1).notifier);

  Future<void> switchToBob() async {
    await pumpEventQueue();
    device.instance.noteRecords = notes();
    await device.switchTo('b2');
  }

  void expectBobUntouched() => expect(
    device.container.read(documentNotesProvider(1)).value!.map((n) => n.text),
    ['Paid'],
  );

  test('a note added after the switch does not show in the other '
      'Account', () async {
    final answer = device.hold('POST', '/api/documents/1/notes');
    final pending = controller().add('Call them');
    await switchToBob();
    await device.expectNothingLoaded(() async {
      answer.complete();
      await pending;
    });
    expectBobUntouched();
  });

  test('a note deleted after the switch stays in the other '
      'Account', () async {
    final answer = device.hold('DELETE', '/api/documents/1/notes/7');
    final pending = controller().delete(7);
    await switchToBob();
    await device.expectNothingLoaded(() async {
      answer.complete();
      await pending;
    });
    expectBobUntouched();
  });

  test('a change cut off by the switch is no ordinary error', () async {
    final answer = device.hold('POST', '/api/documents/1/notes');
    final pending = expectLater(
      controller().add('Call them'),
      throwsA(isA<AccountChanged>()),
    );
    await switchToBob();
    answer.completeError(closedConnection());
    await pending;
    expectBobUntouched();
  });
}
