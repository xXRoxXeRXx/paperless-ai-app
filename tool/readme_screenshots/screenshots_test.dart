// Renders the README screenshots with made-up data. See README.md.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../test/support/app_shell.dart';
import '../../test/support/archive_chat.dart';
import '../../test/support/fake_credential_store.dart';
import '../../test/support/fake_instance.dart';
import '../../test/support/test_app.dart';

/// Where the demo letters are read from and the raw screenshots go.
const dir = 'build/readme_screenshots';

/// Gives each demo Document its own thumbnail.
class DemoAdapter implements HttpClientAdapter {
  DemoAdapter(this.inner);
  final FakeInstance inner;
  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? s,
    Future<void>? c,
  ) async {
    final m = RegExp(r'/api/documents/(\d+)/thumb$').firstMatch(o.uri.path);
    if (m != null) {
      return ResponseBody.fromBytes(
        File('$dir/data/${m[1]}.png').readAsBytesSync(),
        200,
        headers: {
          'content-type': ['image/png'],
        },
      );
    }
    return inner.fetch(o, s, c);
  }

  @override
  void close({bool force = false}) {}
}

FakeDocument doc(
  int id,
  String title,
  String day,
  int from,
  int type,
  List<int> tags,
) => FakeDocument(
  id,
  title: title,
  created: day,
  added: '${day}T08:12:00.000Z',
  correspondent: from,
  documentType: type,
  tags: tags,
  pageCount: 1,
  libraryId: 1,
);

FakeInstance demo() =>
    FakeInstance(
        version: '4.10.0',
        calendarEnabled: true,
        keys: {
          FakeInstance.validKey: const FakeApiKey(
            username: 'alex',
            displayName: 'Alex',
          ),
        },
      )
      ..correspondents = const [
        FakeMetadataItem(1, 'Northwind Energy'),
        FakeMetadataItem(2, 'Lakeside Insurance'),
        FakeMetadataItem(3, 'Maple Dental'),
        FakeMetadataItem(4, 'City of Brookfield'),
        FakeMetadataItem(5, 'Fernway Internet'),
        FakeMetadataItem(6, 'Oakridge School'),
        FakeMetadataItem(7, 'Juniper Bikes'),
        FakeMetadataItem(8, 'Harbor Property'),
      ]
      ..documentTypes = const [
        FakeMetadataItem(1, 'Bill'),
        FakeMetadataItem(2, 'Contract'),
        FakeMetadataItem(3, 'Notice'),
      ]
      ..tags = const [
        FakeMetadataItem(1, 'Utilities', color: '#1f78b4'),
        FakeMetadataItem(2, 'Home', color: '#33a02c'),
        FakeMetadataItem(3, 'Insurance', color: '#6a3d9a'),
        FakeMetadataItem(4, 'Health', color: '#e31a1c'),
        FakeMetadataItem(5, 'Tax', color: '#ff7f00'),
        FakeMetadataItem(6, 'School', color: '#b15928'),
      ]
      ..documents = [
        doc(1, 'Electricity bill November', '2026-11-28', 1, 1, [1, 2]),
        doc(2, 'Home insurance renewal 2027', '2026-11-25', 2, 2, [3, 2]),
        doc(3, 'Dental check-up invoice', '2026-11-21', 3, 1, [4]),
        doc(4, 'Property tax assessment 2026', '2026-11-18', 4, 3, [5, 2]),
        doc(5, 'Fiber internet contract', '2026-11-12', 5, 2, [1]),
        doc(6, 'Parents’ evening minutes', '2026-11-09', 6, 3, [6]),
        doc(7, 'Bicycle service receipt', '2026-11-04', 7, 1, [2]),
        doc(8, 'Rental agreement garage', '2026-10-27', 8, 2, [2]),
        doc(9, 'Resident parking permit', '2026-10-19', 4, 3, [2]),
        doc(10, 'Travel insurance policy', '2026-10-08', 2, 2, [3]),
      ]
      ..calendarEvents = const [
        FakeCalendarEvent(
          1,
          title: 'Electricity payment due',
          date: '2026-12-03',
          documentId: 1,
          documentTitle: 'Electricity bill November',
        ),
        FakeCalendarEvent(
          2,
          title: 'Cancel internet contract by',
          date: '2026-12-05',
          documentId: 5,
          documentTitle: 'Fiber internet contract',
          kind: 'deadline',
        ),
        FakeCalendarEvent(
          3,
          title: 'School winter concert',
          date: '2026-12-08',
          time: '17:00',
          documentId: 6,
          documentTitle: 'Parents’ evening minutes',
          kind: 'appointment',
        ),
        FakeCalendarEvent(
          4,
          title: 'Dental follow-up',
          date: '2026-12-15',
          time: '09:30',
          documentId: 3,
          documentTitle: 'Dental check-up invoice',
          kind: 'appointment',
        ),
        FakeCalendarEvent(
          5,
          title: 'Insurance premium due',
          date: '2026-12-18',
          documentId: 2,
          documentTitle: 'Home insurance renewal 2027',
        ),
        FakeCalendarEvent(
          6,
          title: 'Property tax due',
          date: '2027-01-15',
          documentId: 4,
          documentTitle: 'Property tax assessment 2026',
        ),
        FakeCalendarEvent(
          7,
          title: 'Travel policy expires',
          date: '2027-01-31',
          documentId: 10,
          documentTitle: 'Travel insurance policy',
          kind: 'expiry',
        ),
      ]
      ..chatChunks = [
        FakeSse.sources(const [
          FakeSemanticSource(
            1,
            title: 'Electricity bill November',
            score: .93,
            correspondent: 'Northwind Energy',
          ),
          FakeSemanticSource(
            2,
            title: 'Home insurance renewal 2027',
            score: .9,
            correspondent: 'Lakeside Insurance',
          ),
          FakeSemanticSource(
            5,
            title: 'Fiber internet contract',
            score: .8,
            correspondent: 'Fernway Internet',
          ),
        ]),
        FakeSse.delta(
          'You have **two payments** coming up in December:\n\n'
          '- **Electricity**: \$84.20 to Northwind Energy, due **December 3** [1]\n'
          '- **Home insurance**: \$312.00 to Lakeside Insurance, due **December 18** [2]\n\n'
          'Also note: your internet contract renews unless you cancel by **December 5** [3].',
        ),
        FakeSse.done(),
      ];

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    await t.pump(const Duration(milliseconds: 200));
  }
}

Future<void> shoot(WidgetTester t, String name) async {
  await settle(t);
  final layer = t.binding.renderViews.first.debugLayer! as OffsetLayer;
  await t.runAsync(() async {
    final image = await layer.toImage(Offset.zero & t.view.physicalSize);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() async {
    Directory('$dir/out').createSync(recursive: true);
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final f in manifest.cast<Map<String, dynamic>>()) {
      final loader = FontLoader(f['family'] as String);
      for (final a in f['fonts'] as List) {
        loader.addFont(rootBundle.load((a as Map)['asset'] as String));
      }
      await loader.load();
    }
  });

  void shot(String name, Future<void> Function(WidgetTester) go) =>
      testWidgets(name, (t) async {
        t.view
          ..devicePixelRatio = 3
          ..physicalSize = const Size(1320, 2868)
          ..padding = const FakeViewPadding(top: 156, bottom: 72)
          ..viewPadding = const FakeViewPadding(top: 156, bottom: 72);
        addTearDown(t.view.reset);
        debugDisableShadows = false;
        try {
          final instance = demo();
          for (final d in instance.documents) {
            instance.files[d.id] = File('$dir/data/${d.id}.pdf')
                .readAsBytesSync();
          }
          await pumpTestApp(
            t,
            locale: const Locale('en'),
            httpAdapter: DemoAdapter(instance),
            store: FakeCredentialStore(fakeInstanceCredentials),
            now: DateTime(2026, 12, 2, 9, 41),
          );
          await go(t);
          await shoot(t, name);
        } finally {
          debugDisableShadows = true;
        }
      });

  shot('dashboard', (t) async {});
  shot('documents', (t) => openTab(t, 'Documents'));
  shot('calendar', (t) => openFromNavigationMenu(t, 'Calendar'));
  shot('chat', (t) async {
    await openTab(t, 'Chat');
    await sendChatQuestion(t, 'Which bills are due in December?');
    FocusManager.instance.primaryFocus?.unfocus();
  });
  shot('document_viewer', (t) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => Directory('$dir/out').absolute.path,
    );
    await t.runAsync(() async => pdfrxFlutterInitialize());
    await openTab(t, 'Documents');
    await t.tap(find.text('Electricity bill November'));
    await settle(t);
    await settle(t);
  });
}
