import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/share/share_service.dart';
import 'package:paperless_ai/core/widgets/app_progress_bar.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/fake_share_service.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
  apiKey: FakeNgxInstance.validToken,
  instanceType: InstanceType.paperlessNgx,
);

FakeNgxInstance _instance() => FakeNgxInstance()
  ..documents = [
    FakeNgxDocument(id: 1, title: 'Power bill'),
    FakeNgxDocument(id: 2, title: 'Rent', userCanChange: false),
  ];

Future<void> _select(
  WidgetTester tester,
  FakeNgxInstance ngx,
  FakeShareService share,
  List<String> titles,
) async {
  await pumpTestApp(
    tester,
    locale: const Locale('en'),
    httpAdapter: ngx,
    share: share,
    store: FakeCredentialStore(_credentials),
  );
  await tester.tap(find.text('Documents'));
  await tester.pumpAndSettle();
  await tester.longPress(find.text(titles.first));
  await tester.pumpAndSettle();
  for (final title in titles.skip(1)) {
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
  }
}

/// Lets the file I/O of a download run, which the fake clock does not.
Future<void> _settleIo(WidgetTester tester) async {
  for (var i = 0; i < 25; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 20));
    if (find.byType(AppProgressBar).evaluate().isEmpty) break;
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('downloads the selected originals as a ZIP and saves it', (
    tester,
  ) async {
    final ngx = _instance();
    final share = FakeShareService();
    await _select(tester, ngx, share, ['Power bill', 'Rent']);

    await tester.tap(find.byTooltip('Download selected'));
    await _settleIo(tester);

    final request = ngx.requests.singleWhere(
      (r) => r.uri.path == '/api/documents/bulk_download/',
    );
    expect(request.method, 'POST');
    expect((request.data as Map)['content'], 'originals');
    expect((request.data as Map)['documents'] as List, unorderedEquals([1, 2]));
    expect(share.saved.single.name, 'documents.zip');
    expect(share.saved.single.mimeType, 'application/zip');
    expect(share.saved.single.bytes, ngx.zipDownloadBytes);
    expect(find.text('Archive saved.'), findsOneWidget);
    expect(find.text('2 selected'), findsNothing);
  });

  testWidgets('shows progress and can be cancelled', (tester) async {
    final chunks = StreamController<Uint8List>();
    final ngx = _instance()
      ..zipDownloadStream = chunks
      ..zipDownloadLength = 6;
    final share = FakeShareService();
    await _select(tester, ngx, share, ['Power bill']);

    await tester.tap(find.byTooltip('Download selected'));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    chunks.add(Uint8List.fromList([1, 2, 3]));
    await tester.pump(const Duration(milliseconds: 20));

    expect(find.text('Downloading ZIP…'), findsOneWidget);
    expect(
      tester.widget<AppProgressBar>(find.byType(AppProgressBar)).value,
      0.5,
    );

    await tester.tap(find.byTooltip('Cancel download'));
    await _settleIo(tester);

    expect(ngx.zipDownloadCancellations, 1);
    expect(share.saved, isEmpty);
    expect(find.text('1 selected'), findsOneWidget);
  });

  testWidgets('a Document the user may not view is explained', (tester) async {
    final ngx = _instance();
    final share = FakeShareService();
    await _select(tester, ngx, share, ['Power bill', 'Rent']);
    ngx.documents[1].userCanView = false;

    await tester.tap(find.byTooltip('Download selected'));
    await _settleIo(tester);

    expect(share.saved, isEmpty);
    expect(
      find.text(
        'Could not download the selected documents: '
        'No permission for at least one of the selected documents.',
      ),
      findsOneWidget,
    );
    expect(find.text('2 selected'), findsOneWidget);
  });

  testWidgets('an archive too large to save on the device is explained and '
      'keeps the selection', (tester) async {
    final share = FakeShareService()
      ..failure = const SaveTooLargeError(1 << 30);
    await _select(tester, _instance(), share, ['Power bill']);

    await tester.tap(find.byTooltip('Download selected'));
    await _settleIo(tester);
    // The save fails only once the download is done; let its outcome arrive.
    await _settleIo(tester);

    expect(share.saved, isEmpty);
    expect(
      find.text(
        'The selected documents are too large to save on this device at '
        'once. Select fewer documents.',
      ),
      findsOneWidget,
    );
    expect(find.text('1 selected'), findsOneWidget);
  });

  testWidgets('cancelling the save dialog keeps the selection', (tester) async {
    final share = FakeShareService()..confirmSave = false;
    await _select(tester, _instance(), share, ['Power bill']);

    await tester.tap(find.byTooltip('Download selected'));
    await _settleIo(tester);

    expect(share.saved, isEmpty);
    expect(find.text('1 selected'), findsOneWidget);
    expect(find.text('Archive saved.'), findsNothing);
  });
}
