import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_shell.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_document_picker.dart';
import '../../support/fake_document_scanner.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

/// Starts the app already connected to [instance], on the Overview.
Future<void> _startConnected(
  WidgetTester tester,
  FakeInstance instance, {
  FakeDocumentPicker? picker,
  FakeDocumentScanner? scanner,
  Locale locale = const Locale('en'),
}) => pumpTestApp(
  tester,
  locale: locale,
  picker: picker,
  scanner: scanner,
  instance: instance,
  store: FakeCredentialStore(fakeInstanceCredentials),
);

/// Sets the screen to [size] logical pixels.
void _screen(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

FakeInstance _instanceWith(int count) =>
    FakeInstance()
      ..documents = [for (var id = 1; id <= count; id++) FakeDocument(id)];

void main() {
  testWidgets('Capabilities that allow uploading show the FAB menu button, '
      'closed', (tester) async {
    await _startConnected(tester, FakeInstance());

    expect(addDocumentFab, findsOneWidget);
    expect(find.byTooltip('Add a document'), findsOneWidget);
    expect(find.text('Scan document'), findsNothing);
    expect(find.text('Upload file'), findsNothing);
  });

  testWidgets('tapping it shows "Scan document", "Upload photo" and "Upload '
      'file" above it, in that order; tapping again closes it', (tester) async {
    await _startConnected(tester, FakeInstance());

    await tester.tap(addDocumentFab);
    await tester.pumpAndSettle();

    final tops = [
      for (final label in ['Scan document', 'Upload photo', 'Upload file'])
        tester.getTopLeft(find.text(label)).dy,
    ];
    expect(tops, orderedEquals([...tops]..sort()));
    expect(
      find.ancestor(
        of: find.byIcon(Icons.photo_library_outlined),
        matching: find.byType(CompositedTransformFollower),
      ),
      findsOneWidget,
    );
    expect(addDocumentFabBackdrop, findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);

    await tester.tap(addDocumentFab);
    await tester.pumpAndSettle();
    expect(find.text('Scan document'), findsNothing);
    expect(addDocumentFabBackdrop, findsNothing);
  });

  testWidgets('the 24dp add icon shrinks smoothly to a 20dp close icon, in a '
      'button that stays 56dp', (tester) async {
    await _startConnected(tester, FakeInstance());
    Size icon(IconData data) => tester.getSize(
      find.descendant(of: addDocumentFab, matching: find.byIcon(data)),
    );

    expect(icon(Icons.add), const Size.square(24));
    expect(tester.getSize(addDocumentFab), const Size.square(56));

    await tester.tap(addDocumentFab);
    await tester.pump();
    final sizes = <double>[];
    for (var frame = 0; frame < 30; frame++) {
      await tester.pump(const Duration(milliseconds: 10));
      expect(tester.getSize(addDocumentFab), const Size.square(56));
      sizes.add(
        tester
            .getSize(
              find.descendant(of: addDocumentFab, matching: find.byType(Icon)),
            )
            .width,
      );
    }
    expect(
      sizes.where((size) => size > 20.1 && size < 23.9),
      isNotEmpty,
      reason: 'changes along the way instead of jumping',
    );
    await tester.pumpAndSettle();

    expect(icon(Icons.close), const Size.square(20));
    expect(tester.getSize(addDocumentFab), const Size.square(56));
  });

  testWidgets('tapping outside the menu closes it', (tester) async {
    await _startConnected(tester, FakeInstance());

    await tester.tap(addDocumentFab);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 200));
    await tester.pumpAndSettle();

    expect(find.text('Upload file'), findsNothing);
    expect(addDocumentFabBackdrop, findsNothing);
  });

  testWidgets('"Upload file" closes the menu, opens the file picker and '
      'uploads selected files directly', (tester) async {
    final instance = FakeInstance();
    final picker = FakeDocumentPicker([fakeUploadFile('Bill.pdf')]);
    await _startConnected(tester, instance, picker: picker);

    await openFromAddDocumentFab(tester, 'Upload file');

    expect(find.text('Upload file'), findsNothing, reason: 'closed again');
    expect(addDocumentFabBackdrop, findsNothing);
    expect(find.text('Uploading 1 file…'), findsOneWidget);
    expect(instance.uploads.single.fileName, 'Bill.pdf');
    expect(addDocumentFab, findsOneWidget, reason: 'stays on Overview');
  });

  testWidgets('"Upload photo" closes the menu, opens the photos and uploads '
      'the chosen ones directly', (tester) async {
    final instance = FakeInstance();
    final picker = FakeDocumentPicker()
      ..photos = [
        fakeUploadFile('IMG_0001.jpg'),
        fakeUploadFile('IMG_0002.jpg'),
      ];
    await _startConnected(tester, instance, picker: picker);

    await openFromAddDocumentFab(tester, 'Upload photo');

    expect(picker.photosOpened, 1);
    expect(picker.opened, 0, reason: 'not the file picker');
    expect(addDocumentFabBackdrop, findsNothing);
    expect(find.text('Uploading 2 files…'), findsOneWidget);
    expect([
      for (final upload in instance.uploads) upload.fileName,
    ], unorderedEquals(['IMG_0001.jpg', 'IMG_0002.jpg']));
  });

  testWidgets('cancelling the photos uploads nothing', (tester) async {
    final instance = FakeInstance();
    final picker = FakeDocumentPicker()..photos = [];
    await _startConnected(tester, instance, picker: picker);

    await openFromAddDocumentFab(tester, 'Upload photo');

    expect(picker.photosOpened, 1);
    expect(instance.uploads, isEmpty);
    expect(find.textContaining('Uploading'), findsNothing);
  });

  testWidgets('"Scan document" closes it and starts a scan', (tester) async {
    final scanner = FakeDocumentScanner([]);
    await _startConnected(tester, FakeInstance(), scanner: scanner);

    await openFromAddDocumentFab(tester, 'Scan document');

    expect(scanner.scans, 1);
    expect(find.text('Scan document'), findsNothing);
    expect(addDocumentFabBackdrop, findsNothing);
  });

  testWidgets('the settled open menu draws its items without opacity or '
      'fractional transforms, so their text stays sharp', (tester) async {
    tester.view.devicePixelRatio = 2.625;
    tester.view.physicalSize = const Size(1080, 2400);
    addTearDown(tester.view.reset);
    await _startConnected(tester, FakeInstance());

    await tester.tap(addDocumentFab);
    await tester.pumpAndSettle();

    // The menu lies in the overlay, under the follower of the button.
    Finder inMenu(Type type) => find.descendant(
      of: find.byType(CompositedTransformFollower),
      matching: find.byType(type),
    );
    for (final label in ['Scan document', 'Upload photo', 'Upload file']) {
      final item = find.text(label);
      for (final layer in [FadeTransition, Opacity, SizeTransition]) {
        expect(
          find.ancestor(of: item, matching: inMenu(layer)),
          findsNothing,
          reason: '$label: no $layer once open',
        );
      }
      // The label lands on whole physical pixels.
      final topLeft = tester.getTopLeft(item) * 2.625;
      expect(topLeft.dx, closeTo(topLeft.dx.roundToDouble(), 0.001));
      expect(topLeft.dy, closeTo(topLeft.dy.roundToDouble(), 0.001));
    }
  });

  testWidgets('closing the menu halfway through opening turns around without '
      'a jump, and it can be opened again on the way', (tester) async {
    await _startConnected(tester, FakeInstance());
    double iconSize() => tester
        .getSize(
          find.descendant(of: addDocumentFab, matching: find.byType(Icon)),
        )
        .width;
    var last = iconSize();
    Future<void> frames(int count) async {
      for (var i = 0; i < count; i++) {
        await tester.pump(const Duration(milliseconds: 8));
        final size = iconSize();
        expect((size - last).abs(), lessThan(0.6));
        last = size;
      }
    }

    await tester.tap(addDocumentFab);
    await tester.pump();
    await frames(8);
    expect(last, inExclusiveRange(20, 24));
    await tester.tap(addDocumentFab);
    await tester.pump();
    await frames(3);
    expect(addDocumentFabBackdrop, findsNothing, reason: 'closing');

    await tester.tap(addDocumentFab);
    await tester.pump();
    await frames(60);
    await tester.pumpAndSettle();
    expect(find.text('Scan document').hitTestable(), findsOneWidget);

    await tester.tap(addDocumentFab);
    await tester.pumpAndSettle();
    expect(find.text('Scan document'), findsNothing);
    expect(last, 20);
    expect(iconSize(), 24);
  });

  for (final delay in [0, 160, 320, 480]) {
    testWidgets('switching tabs ${delay}ms into closing takes the menu away '
        'with its tab, and it opens again afterwards', (tester) async {
      await _startConnected(tester, FakeInstance());
      await tester.tap(addDocumentFab);
      await tester.pumpAndSettle();

      // The first tap only closes the menu.
      await tester.tapAt(tester.getCenter(appShellTab('Chat')));
      await tester.pump();
      for (var ms = 0; ms < delay; ms += 16) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(overviewScreen, findsOneWidget);
      await openTab(tester, 'Chat');

      expect(overviewScreen, findsNothing);
      // The menu is drawn in the root overlay but belongs to the offstage
      // tab, so a plain finder would miss it.
      expect(find.text('Upload file', skipOffstage: false), findsNothing);

      await openTab(tester, 'Overview');
      expect(find.byTooltip('Add a document'), findsOneWidget);
      expect(find.text('Upload file'), findsNothing);
      await tester.tap(addDocumentFab);
      await tester.pumpAndSettle();
      expect(find.text('Scan document').hitTestable(), findsOneWidget);
    });
  }

  testWidgets('with animations turned off on the device, the menu opens and '
      'closes at once', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _startConnected(tester, FakeInstance());

    await tester.tap(addDocumentFab);
    // No time passing.
    await tester.pump();
    await tester.pump();
    expect(find.text('Scan document').hitTestable(), findsOneWidget);
    expect(
      find.descendant(of: addDocumentFab, matching: find.byIcon(Icons.close)),
      findsOneWidget,
    );

    await tester.tap(addDocumentFab);
    await tester.pump();
    await tester.pump();
    expect(find.text('Scan document'), findsNothing);
    expect(find.byTooltip('Add a document'), findsOneWidget);
  });

  testWidgets('an API Key whose Capabilities exclude uploading gets no FAB '
      'menu, on the Overview nor on Documents', (tester) async {
    final instance = _instanceWith(3);
    instance.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'read'});
    await _startConnected(tester, instance);

    expect(addDocumentFab, findsNothing);
    await openTab(tester, 'Documents');
    expect(addDocumentFab, findsNothing);
  });

  testWidgets('a Built-in Archive without a writable Library gets no FAB '
      'menu', (tester) async {
    final instance = FakeInstance()
      ..libraries = const [FakeLibrary(id: 3, name: 'Family', role: 'viewer')];
    await _startConnected(tester, instance);

    expect(addDocumentFab, findsNothing);
  });

  group('on the Documents tab', () {
    testWidgets('the same FAB menu offers scanning and uploading', (
      tester,
    ) async {
      final instance = _instanceWith(3);
      final scanner = FakeDocumentScanner([]);
      final picker = FakeDocumentPicker([fakeUploadFile('Doc.pdf')]);
      await _startConnected(tester, instance, picker: picker, scanner: scanner);
      await openTab(tester, 'Documents');

      expect(addDocumentFab, findsOneWidget);
      await openFromAddDocumentFab(tester, 'Scan document');
      expect(scanner.scans, 1);

      await openFromAddDocumentFab(tester, 'Upload file');
      expect(instance.uploads.single.fileName, 'Doc.pdf');
    });

    testWidgets('the end of the list scrolls clear of the button', (
      tester,
    ) async {
      _screen(tester, const Size(400, 860));
      await _startConnected(tester, _instanceWith(40));
      await openTab(tester, 'Documents');

      final list = find.descendant(
        of: find.byKey(const ValueKey('document-list')),
        matching: find.byType(Scrollable),
      );
      await tester.drag(list.last, const Offset(0, -100000));
      await tester.pumpAndSettle();
      await tester.drag(list.last, const Offset(0, -100000));
      await tester.pumpAndSettle();

      final lastRow = find.text('Document 40');
      expect(lastRow, findsOneWidget);
      final fab = tester.getRect(addDocumentFab);
      final row = tester.getRect(
        find.ancestor(of: lastRow, matching: find.byType(Material)).first,
      );
      expect(row.bottom, lessThanOrEqualTo(fab.top));
    });

    testWidgets('beside an opened Document on a wide screen it sits at the '
        'end of the list pane, not over the Document', (tester) async {
      _screen(tester, const Size(1280, 800));
      await _startConnected(tester, _instanceWith(3));
      await openTab(tester, 'Documents');

      final fab = tester.getRect(addDocumentFab);
      final listPane = tester.getRect(
        find.byKey(const ValueKey('document-list')),
      );
      expect(fab.right, lessThanOrEqualTo(listPane.right));
      expect(fab.right, greaterThan(listPane.right - 32));
    });
  });

  testWidgets('German: the actions are translated', (tester) async {
    await _startConnected(tester, FakeInstance(), locale: const Locale('de'));

    expect(find.byTooltip('Dokument hinzufügen'), findsOneWidget);
    await tester.tap(addDocumentFab);
    await tester.pumpAndSettle();
    expect(find.text('Dokument scannen'), findsOneWidget);
    expect(find.text('Foto hochladen'), findsOneWidget);
    expect(find.text('Datei hochladen'), findsOneWidget);
    expect(find.byTooltip('Schließen'), findsOneWidget);
  });
}
