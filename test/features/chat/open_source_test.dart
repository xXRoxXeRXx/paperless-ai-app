import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

const _waterBill = FakeSemanticSource(
  8,
  title: 'Water bill',
  score: 0.81,
  correspondent: 'City Water',
  created: '2026-03-14',
);

/// Starts connected to [instance], opens the Archive Chat, asks one
/// question and lets its whole answer arrive.
Future<void> _askArchive(
  WidgetTester tester,
  FakeInstance instance, {
  String question = 'What did I pay for water?',
  Locale locale = const Locale('en'),
}) async {
  await pumpTestApp(
    tester,
    locale: locale,
    instance: instance,
    store: FakeCredentialStore(_credentials),
  );
  await tester.tap(
    find.text(locale.languageCode == 'de' ? 'Archiv-Chat' : 'Archive Chat'),
  );
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), question);
  await tester.testTextInput.receiveAction(TextInputAction.send);
  await tester.pumpAndSettle();
}

FakeInstance _instanceAnswering({
  List<FakeDocument> documents = const [
    FakeDocument(8, title: 'Water bill 2026'),
  ],
}) => FakeInstance()
  ..documents = documents
  ..chatChunks = [
    FakeSse.sources(const [_waterBill]),
    FakeSse.delta('You paid 40 EUR [1].'),
    FakeSse.done(),
  ];

void main() {
  testWidgets('tapping a listed Source opens its Document', (tester) async {
    final instance = _instanceAnswering();
    await _askArchive(tester, instance);

    await tester.tap(find.text('Water bill'));
    await tester.pumpAndSettle();

    expect(find.text('Water bill 2026'), findsOneWidget);
    expect(find.text('Details'), findsOneWidget);
    expect(
      instance.requests.where((r) => r.uri.path == '/api/documents/8'),
      isNotEmpty,
    );
  });

  testWidgets('tapping a marker in the answer opens its Document', (
    tester,
  ) async {
    final instance = _instanceAnswering();
    await _askArchive(tester, instance);

    await tester.tap(find.byTooltip('Source 1: Water bill'));
    await tester.pumpAndSettle();

    expect(find.text('Water bill 2026'), findsOneWidget);
    expect(find.text('Details'), findsOneWidget);
  });
}
