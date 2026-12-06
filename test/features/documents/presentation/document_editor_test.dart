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

  /// How often the Calendar (every date) and the upcoming dates (from
  /// today on) were fetched; both read `/api/calendar`.
  ({int calendar, int upcoming}) calendarFetches() {
    final reads = instance.requests.where((r) => r.uri.path == '/api/calendar');
    final upcoming = reads.where(
      (r) => r.uri.queryParameters.containsKey('from'),
    );
    return (
      calendar: reads.length - upcoming.length,
      upcoming: upcoming.length,
    );
  }

  const fetchedOnce = (calendar: 1, upcoming: 1);
  const fetchedAgain = (calendar: 2, upcoming: 2);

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
    expect(calendarFetches(), fetchedOnce);
    return container;
  }

  test('editing a Document fetches the Calendar again', () async {
    final container = await withCalendarShown();

    await container
        .read(documentEditorProvider)
        .update(1, DocumentUpdate(title: 'Renamed', created: DateTime(2026)));
    await container.read(calendarEventsProvider.future);
    await container.read(allUpcomingEventsProvider.future);

    expect(calendarFetches(), fetchedAgain);
  });

  test('a bulk edit fetches the Calendar again', () async {
    final container = await withCalendarShown();

    await container.read(documentEditorProvider).bulkEdit([
      1,
      2,
    ], const DocumentBulkEdit(addTags: ['Urgent']));
    await container.read(calendarEventsProvider.future);
    await container.read(allUpcomingEventsProvider.future);

    expect(calendarFetches(), fetchedAgain);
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

    expect(calendarFetches(), fetchedOnce);
  });
}
