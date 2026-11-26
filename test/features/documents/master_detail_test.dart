import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

const _phone = Size(400, 860);
const _tabletLandscape = Size(1280, 800);
const _tabletPortrait = Size(800, 1280);

/// Sets the screen to [size] logical pixels, as rotating the device does.
Future<void> _resize(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  await tester.pumpAndSettle();
}

/// Starts connected to [instance] at [size] and opens the Document list.
Future<void> _openDocuments(
  WidgetTester tester,
  FakeInstance instance, {
  required Size size,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await pumpTestApp(
    tester,
    locale: const Locale('en'),
    instance: instance,
    store: FakeCredentialStore(_credentials),
  );
  await tester.tap(find.text('Documents'));
  await tester.pumpAndSettle();
}

FakeInstance _instanceWith(int count) =>
    FakeInstance()
      ..documents = [for (var id = 1; id <= count; id++) FakeDocument(id)];

/// The Document list's scrollable, also while it is hidden offstage.
Finder get _list => find
    .descendant(
      of: find.byKey(const ValueKey('document-list'), skipOffstage: false),
      matching: find.byType(Scrollable, skipOffstage: false),
      skipOffstage: false,
    )
    .first;

double _listOffset(WidgetTester tester) =>
    tester.state<ScrollableState>(_list).position.pixels;

void main() {
  group('on a tablet', () {
    testWidgets('the list and the opened Document sit side by side', (
      tester,
    ) async {
      await _openDocuments(tester, _instanceWith(3), size: _tabletLandscape);

      await tester.tap(find.text('Document 2'));
      await tester.pumpAndSettle();

      expect(find.text('Document 1'), findsOneWidget);
      expect(find.text('Document 3'), findsOneWidget);
      expect(find.byType(PdfViewer), findsOneWidget);
      expect(
        tester.getTopLeft(find.byType(PdfViewer)).dx,
        greaterThan(tester.getTopRight(find.text('Document 1')).dx),
      );
    });
  });
}
