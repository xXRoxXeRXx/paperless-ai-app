import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/connection/account_work.dart';
import 'package:paperless_ai/features/documents/presentation/document_list_controller.dart';
import 'package:paperless_ai/features/metadata/data/metadata_repository.dart';
import 'package:paperless_ai/features/metadata/presentation/metadata_controller.dart';

import '../../../support/account_switch.dart';
import '../../../support/fake_instance.dart';

void main() {
  const tags = [FakeMetadataItem(5, 'Invoice', documentCount: 2, libraryId: 1)];
  final provider = metadataItemsProvider(MetadataKind.tags);
  late AccountSwitchTest device;

  setUp(() async {
    device = await AccountSwitchTest.start(FakeInstance()..tags = tags);
    device
      ..show(provider)
      ..show(documentMetadataProvider)
      ..show(documentListProvider);
    await device.settle();
  });

  MetadataListController controller() =>
      device.container.read(provider.notifier);

  final changes = <String, (String, String, Future<Object?> Function())>{
    'creating': (
      'POST',
      '/api/tags',
      () => controller().create(name: 'Receipt', libraryId: 1),
    ),
    'renaming': (
      'PATCH',
      '/api/tags/5',
      () => controller().updateItem(5, name: 'Bill').then((_) => null),
    ),
    'deleting': (
      'DELETE',
      '/api/tags/5',
      () => controller().deleteItem(5).then((_) => null),
    ),
  };
  for (final MapEntry(key: name, value: (method, path, run))
      in changes.entries) {
    test('$name answered after the switch leaves the other Account as it '
        'is', () async {
      final answer = device.hold(method, path);
      final pending = run();
      await pumpEventQueue();
      device.instance.tags = tags;
      await device.switchTo('b2');

      await device.expectNothingLoaded(() async {
        answer.complete();
        await pending;
      });

      expect(device.container.read(provider).value!.map((t) => t.name), [
        'Invoice',
      ]);
    });

    test('$name cut off by the switch is no ordinary error', () async {
      final answer = device.hold(method, path);
      final pending = expectLater(run(), throwsA(isA<AccountChanged>()));
      await pumpEventQueue();
      await device.switchTo('b2');

      await device.expectNothingLoaded(() async {
        answer.completeError(closedConnection());
        await pending;
      });
    });
  }

  test('a refresh cut off by the switch stays silent', () async {
    final answer = device.hold('GET', '/api/tags');
    final pending = controller().refresh();
    await pumpEventQueue();
    device.instance.holdRequest = null;
    await device.switchTo('b2');

    await device.expectNothingLoaded(() async {
      answer.completeError(closedConnection());
      await pending;
    });
  });
}
