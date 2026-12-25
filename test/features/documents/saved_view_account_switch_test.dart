import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/connection/account_work.dart';
import 'package:paperless_ai/features/documents/data/document_query.dart';
import 'package:paperless_ai/features/documents/data/saved_view.dart';
import 'package:paperless_ai/features/documents/presentation/saved_views_controller.dart';

import '../../support/account_switch.dart';
import '../../support/fake_instance.dart';

void main() {
  const draft = SavedViewDraft(
    name: 'Leases',
    query: DocumentQuery(text: 'lease'),
  );
  late AccountSwitchTest device;

  setUp(() async {
    device = await AccountSwitchTest.start(
      FakeInstance()
        ..savedViews = const [
          FakeSavedView(
            id: 1,
            name: 'Taxes',
            filter: {'q': 'tax'},
            owner: 'anna',
          ),
        ],
    );
    device
      ..show(savedViewsProvider)
      ..show(openSavedViewProvider);
    await device.settle();
  });

  SavedViewActions actions() => device.container.read(savedViewActionsProvider);
  SavedView? open() => device.container.read(openSavedViewProvider);
  SavedView taxes() => device.container.read(savedViewsProvider).value!.single;

  test('without a switch a saved view opens', () async {
    await actions().save(draft);

    expect(open()?.name, 'Leases');
  });

  test('a view saved after the switch does not open in the other '
      'Account', () async {
    final answer = device.hold('POST', '/api/saved-views');
    final pending = actions().save(draft);
    await pumpEventQueue();
    await device.switchTo('b2');

    await device.expectNothingLoaded(() async {
      answer.complete();
      await pending;
    });

    expect(open(), isNull);
  });

  test('a switch while the views are read again does not open the view '
      'either', () async {
    final answer = device.hold('GET', '/api/saved-views');
    final pending = actions().save(draft);
    await pumpEventQueue();
    await device.switchTo('b2');
    answer.complete();
    await pending;
    await pumpEventQueue();

    expect(open(), isNull);
  });

  test('renaming and deleting read nothing again in the other '
      'Account', () async {
    final view = taxes();
    final renamed = device.hold('PATCH', '/api/saved-views/1');
    final renaming = actions().rename(view, 'Tax');
    await pumpEventQueue();
    await device.switchTo('b2');
    await device.expectNothingLoaded(() async {
      renamed.complete();
      await renaming;
    });

    await device.switchTo('a1');
    final deleted = device.hold('DELETE', '/api/saved-views/1');
    final deleting = expectLater(
      actions().delete(view),
      throwsA(isA<AccountChanged>()),
    );
    await pumpEventQueue();
    await device.switchTo('b2');
    await device.expectNothingLoaded(() async {
      deleted.completeError(closedConnection());
      await deleting;
    });
  });
}
