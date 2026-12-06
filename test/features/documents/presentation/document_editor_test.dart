import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/features/calendar/presentation/calendar_providers.dart';
import 'package:paperless_ai/features/documents/data/document_update.dart';
import 'package:paperless_ai/features/documents/presentation/document_editor.dart';

import '../../../support/fake_credential_store.dart';
import '../../../support/fake_instance.dart';
import '../../../support/test_container.dart';

void main() {
  late FakeInstance instance;

  setUp(
    () =>
        instance = FakeInstance(calendarEnabled: true)
          ..documents = const [FakeDocument(1), FakeDocument(2)],
  );

  int calendarFetches() =>
      instance.requests.where((r) => r.uri.path == '/api/calendar').length;

  /// A connected container whose Calendar and upcoming dates are loaded.
  Future<ProviderContainer> withCalendarShown() async {
    final container = testContainer(
      instance: instance,
      store: FakeCredentialStore(fakeInstanceCredentials),
    );
    await container.read(connectionControllerProvider.future);
    for (final provider in [
      calendarEventsProvider,
      allUpcomingEventsProvider,
    ]) {
      container.listen(provider, (_, _) {});
      await container.read(provider.future);
    }
    expect(calendarFetches(), 2);
    return container;
  }

  test('editing a Document fetches the Calendar again', () async {
    final container = await withCalendarShown();

    await container
        .read(documentEditorProvider)
        .update(1, DocumentUpdate(title: 'Renamed', created: DateTime(2026)));
    await container.read(calendarEventsProvider.future);
    await container.read(allUpcomingEventsProvider.future);

    expect(calendarFetches(), 4);
  });

  test('a bulk edit fetches the Calendar again', () async {
    final container = await withCalendarShown();

    await container.read(documentEditorProvider).bulkEdit([
      1,
      2,
    ], const DocumentBulkEdit(addTags: ['Urgent']));
    await container.read(calendarEventsProvider.future);
    await container.read(allUpcomingEventsProvider.future);

    expect(calendarFetches(), 4);
  });

  test('a bulk edit that changed nothing does not', () async {
    instance.failEditIds = {1, 2};
    final container = await withCalendarShown();

    await container.read(documentEditorProvider).bulkEdit([
      1,
      2,
    ], const DocumentBulkEdit(addTags: ['Urgent']));
    await container.read(calendarEventsProvider.future);
    await container.read(allUpcomingEventsProvider.future);

    expect(calendarFetches(), 2);
  });
}
