import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/pinned_documents/pinned_documents_store.dart';

import '../../support/app_shell.dart';
import '../../support/fake_app_cache.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_pinned_documents_store.dart';
import '../../support/test_app.dart';

final Uint8List _samplePng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

Future<void> _startConnected(
  WidgetTester tester,
  FakeInstance instance, {
  FakePinnedDocumentsStore? pinnedDocuments,
  FakeAppCache? cache,
  Locale locale = const Locale('en'),
}) => pumpTestApp(
  tester,
  locale: locale,
  instance: instance,
  store: FakeCredentialStore(fakeInstanceCredentials),
  pinnedDocuments: pinnedDocuments,
  cache: cache,
);

void main() {
  testWidgets('hides the Pinned documents section when nothing is pinned', (
    tester,
  ) async {
    await _startConnected(tester, FakeInstance());

    expect(find.text('Pinned documents'), findsNothing);
  });

  testWidgets(
    'pinning a Document from Document Detail shows it on the Overview and '
    'unpinning removes it',
    (tester) async {
      final instance = FakeInstance()
        ..documents = const [
          FakeDocument(
            1,
            title: 'Passport',
            correspondent: 3,
            mimeType: 'image/png',
            added: '2026-11-20T08:00:00Z',
          ),
        ];
      final pinnedStore = FakePinnedDocumentsStore();
      await _startConnected(tester, instance, pinnedDocuments: pinnedStore);

      // Open the Document from Recent documents.
      await tester.scrollUntilVisible(
        find.text('Passport'),
        100,
        scrollable: overviewList,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Passport'));
      await tester.pumpAndSettle();

      // Pin it from the Document Detail overflow menu.
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();
      expect(find.text('Pin to overview'), findsOneWidget);
      await tester.tap(find.text('Pin to overview'));
      await tester.pumpAndSettle();

      expect(find.text('Pinned for quick offline access'), findsOneWidget);
      expect(pinnedStore.entries.keys, [1]);

      // Overflow menu now offers Unpin.
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();
      expect(find.text('Unpin from overview'), findsOneWidget);
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();

      // Return to Overview: Pinned documents strip is visible with the card.
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.drag(overviewList, const Offset(0, 400));
      await tester.pumpAndSettle();

      expect(find.text('Pinned documents'), findsOneWidget);
      expect(find.byTooltip('Unpin'), findsOneWidget);

      // Unpin directly from the Overview card hides the section again.
      await tester.tap(find.byTooltip('Unpin'));
      await tester.pumpAndSettle();

      expect(find.text('Pinned documents'), findsNothing);
      expect(pinnedStore.entries, isEmpty);
    },
  );

  testWidgets(
    'tapping a pinned Document on the Overview opens it even when offline',
    (tester) async {
      final instance = FakeInstance()
        ..documents = const [
          FakeDocument(42, title: 'Health Insurance', mimeType: 'image/png'),
        ];
      final cache = FakeAppCache();
      final pinnedStore = FakePinnedDocumentsStore();

      // Pre-populate a pinned Document with its offline PNG bytes & thumbnail.
      await pinnedStore.save(
        PinnedDocument(
          documentId: 42,
          title: 'Health Insurance',
          correspondent: 'ACME Corp',
          pinnedAt: DateTime.utc(2026, 11, 20),
        ),
        fileBytes: _samplePng,
        thumbnailBytes: _samplePng,
      );

      // Instance is completely unreachable (offline).
      instance.failRequest = (_) => 503;

      await _startConnected(
        tester,
        instance,
        pinnedDocuments: pinnedStore,
        cache: cache,
      );

      expect(find.text('Pinned documents'), findsOneWidget);
      expect(find.text('Health Insurance'), findsOneWidget);

      await tester.tap(find.text('Health Insurance'));
      await tester.pumpAndSettle();

      // Document Detail opens with the pinned title and renders the offline image.
      expect(find.widgetWithText(AppBar, 'Health Insurance'), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
    },
  );

  testWidgets('German: pinned section heading is translated', (tester) async {
    final pinnedStore = FakePinnedDocumentsStore();
    await pinnedStore.save(
      PinnedDocument(
        documentId: 1,
        title: 'Reisepass',
        pinnedAt: DateTime.utc(2026, 11, 20),
      ),
      fileBytes: _samplePng,
      thumbnailBytes: _samplePng,
    );
    await _startConnected(
      tester,
      FakeInstance(),
      pinnedDocuments: pinnedStore,
      locale: const Locale('de'),
    );

    expect(find.text('Angeheftete Dokumente'), findsOneWidget);
    expect(find.byTooltip('Lösen'), findsOneWidget);
  });
}
