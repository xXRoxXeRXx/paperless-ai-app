import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/pinned_documents/pinned_documents_store.dart';
import 'package:paperless_ai/features/documents/presentation/pinned_documents_controller.dart';

import '../../support/account_switch.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_pinned_documents_store.dart';

/// A store whose [readAll] waits for [gate] once it is set.
class _SlowStore extends FakePinnedDocumentsStore {
  Completer<void>? gate;

  @override
  Future<List<PinnedDocument>> readAll() async {
    final entries = await super.readAll();
    await gate?.future;
    return entries;
  }
}

void main() {
  late AccountSwitchTest device;
  late _SlowStore anna;

  setUp(() async {
    device = await AccountSwitchTest.start(
      FakeInstance()
        ..documents = const [
          FakeDocument(1, title: 'Passport', mimeType: 'image/png'),
        ],
    );
    anna = _SlowStore();
    device.stores.pinnedDocuments['a1'] = anna;
    device.show(pinnedDocumentsProvider);
    await device.settle();
  });

  PinnedDocumentsController pins() =>
      device.container.read(pinnedDocumentsProvider.notifier);

  List<PinnedDocument> shown() =>
      device.container.read(pinnedDocumentsProvider).value!;

  void expectNothingLeft() {
    expect(anna.entries, isEmpty);
    expect(anna.files, isEmpty);
    expect(anna.thumbnails, isEmpty);
    final bob = device.stores.pinnedDocumentsOf('b2');
    expect(bob.entries, isEmpty);
    expect(bob.files, isEmpty);
  }

  test('a Document whose file arrives after the switch is pinned in its own '
      'Account only', () async {
    final answer = device.hold('GET', '/api/documents/1/file');
    final pending = pins().pin(1, title: 'Passport');
    await pumpEventQueue();
    await device.switchTo('b2');
    answer.complete();

    expect(await pending, PinOutcome.pinned);
    expect(anna.entries.keys, [1]);
    expect(anna.files.keys, [1]);
    expect(shown(), isEmpty);
    expect(device.stores.pinnedDocumentsOf('b2').entries, isEmpty);
  });

  test('a file cut off by the switch pins nothing, and is no error', () async {
    final answer = device.hold('GET', '/api/documents/1/file');
    final pending = pins().pin(1, title: 'Passport');
    await pumpEventQueue();
    await device.switchTo('b2');
    answer.completeError(closedConnection());

    expect(await pending, PinOutcome.cutOff);
    expectNothingLeft();
  });

  for (final path in ['/api/documents/1/file', '/api/documents/1/thumb']) {
    test('signing out before $path arrives leaves nothing on the '
        'device', () async {
      final answer = device.hold('GET', path);
      final pending = pins().pin(1, title: 'Passport');
      await pumpEventQueue();
      await device.signOut();
      answer.complete();

      expect(await pending, PinOutcome.cutOff);
      expectNothingLeft();
    });
  }

  test('dropping an offline copy brings nothing back after signing '
      'out', () async {
    await anna.save(
      PinnedDocument(
        documentId: 1,
        title: 'Passport',
        pinnedAt: DateTime.utc(2026, 12),
      ),
      fileBytes: Uint8List(1),
    );
    final gate = anna.gate = Completer<void>();
    final dropping = pins().dropOfflineCopy(1);
    await pumpEventQueue();
    final signingOut = device.signOut();
    await pumpEventQueue();
    gate.complete();
    await Future.wait([dropping, signingOut]);

    expectNothingLeft();
  });
}
