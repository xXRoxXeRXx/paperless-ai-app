import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/documents/presentation/document_invalidation.dart';
import 'package:paperless_ai/features/documents/presentation/document_page_edit_controller.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/test_app.dart';

final _aiCredentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

final _ngxCredentials = Credentials(
  url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
  apiKey: FakeNgxInstance.validToken,
  instanceType: InstanceType.paperlessNgx,
);

final List<Override> _overrides = [
  pageEditCheckIntervalProvider.overrideWithValue(
    const Duration(milliseconds: 100),
  ),
];

/// Opens the Document list on a tall surface and selects [titles].
Future<void> _select(
  WidgetTester tester,
  List<String> titles, {
  FakeInstance? instance,
  FakeNgxInstance? ngx,
  FakeCredentialStore? store,
}) async {
  tester.view.physicalSize = Size(
    tester.view.physicalSize.width,
    tester.view.physicalSize.height * 3,
  );
  addTearDown(tester.view.resetPhysicalSize);
  await pumpTestApp(
    tester,
    locale: const Locale('en'),
    instance: instance,
    httpAdapter: ngx,
    store:
        store ??
        FakeCredentialStore(ngx == null ? _aiCredentials : _ngxCredentials),
    overrides: _overrides,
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

Future<void> _openSheet(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Merge selected'));
  await tester.pumpAndSettle();
}

/// Pumps [duration] in small steps, for answers and timers to arrive.
Future<void> _pumpFor(WidgetTester tester, Duration duration) async {
  const step = Duration(milliseconds: 50);
  for (var t = Duration.zero; t < duration; t += step) {
    await tester.pump(step);
  }
}

FakeInstance _paperlessAi({
  List<FakeDocument>? documents,
  Set<String>? scopes,
  String version = '4.8.2',
}) =>
    FakeInstance(
        version: version,
        keys: {
          FakeInstance.validKey: scopes == null
              ? const FakeApiKey()
              : FakeApiKey(scopes: scopes),
        },
      )
      ..documents =
          documents ??
          const [
            FakeDocument(1, title: 'Letter'),
            FakeDocument(2, title: 'Appendix'),
            FakeDocument(3, title: 'Cover'),
          ];

void main() {
  group('Paperless-AI', () {
    testWidgets('a merge answered after an Account switch says and opens '
        'nothing in the other Account', (tester) async {
      final answer = Completer<void>();
      final instance = FakeInstance(
        version: '4.8.2',
        keys: {
          FakeInstance.validKey: const FakeApiKey(),
          fakeBobApiKey: const FakeApiKey(),
        },
      )..documents = _paperlessAi().documents;
      await _select(
        tester,
        ['Letter', 'Appendix'],
        instance: instance,
        store: twoAccountsStore(),
      );
      await _openSheet(tester);
      instance.holdRequest = (request) =>
          request.path.endsWith('/merge') ? answer.future : null;
      await tester.tap(find.widgetWithText(FilledButton, 'Merge'));
      await _pumpFor(tester, const Duration(seconds: 1));
      expect(instance.mergeRequests, hasLength(1));

      final container = ProviderScope.containerOf(
        tester.element(find.byType(Scaffold).first),
      );
      await container
          .read(connectionControllerProvider.notifier)
          .switchAccount('b2');
      answer.complete();
      await _pumpFor(tester, const Duration(seconds: 2));

      expect(find.byType(SnackBar), findsNothing);
      // Still the Document list.
      expect(find.text('Appendix'), findsOneWidget);
    });

    testWidgets('merges the selected PDFs in the chosen order and opens the '
        'new document', (tester) async {
      final semantics = tester.ensureSemantics();
      final instance = _paperlessAi();
      await _select(tester, [
        'Letter',
        'Appendix',
        'Cover',
      ], instance: instance);
      await _openSheet(tester);

      expect(find.text('Merge 3 documents?'), findsOneWidget);
      // Screen readers move a Document with the list's own actions.
      tester.semantics.customAction(
        find.semantics.byLabel(RegExp('Cover')),
        const CustomSemanticsAction(label: 'Move to the start'),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Title'),
        'Contract',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Merge'));
      await tester.pumpAndSettle();

      final request = instance.mergeRequests.single as Map;
      expect((request['ids'] as List).first, 3);
      expect(request['ids'], unorderedEquals([1, 2, 3]));
      expect(request['title'], 'Contract');
      expect(request['deleteOriginals'], isFalse);
      expect(find.text('Documents merged'), findsOneWidget);
      // The new Document is open; the selection has ended.
      expect(find.text('Contract'), findsWidgets);
      expect(find.text('3 selected'), findsNothing);
      semantics.dispose();
    });

    testWidgets('moves the originals to the Trash when asked', (tester) async {
      final instance = _paperlessAi();
      await _select(tester, ['Letter', 'Appendix'], instance: instance);
      await _openSheet(tester);

      await tester.tap(find.text('Move the originals to the trash'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Merge'));
      await tester.pumpAndSettle();

      expect((instance.mergeRequests.single as Map)['deleteOriginals'], isTrue);
      // The merged Document is left; the originals are gone.
      expect(instance.documents.map((d) => d.id), [4, 3]);
    });

    testWidgets('a merge without an answer is not called failed and shows '
        'what the Instance holds', (tester) async {
      final instance = _paperlessAi()
        ..loseAnswer = (request) =>
            request.path.endsWith('/merge') ? FakeLostAnswer.timeout : null;
      await _select(tester, ['Letter', 'Appendix'], instance: instance);
      await _openSheet(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'Title'),
        'Contract',
      );
      await tester.tap(find.text('Move the originals to the trash'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Merge'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('It may still merge the documents'),
        findsOneWidget,
      );
      // It did merge: the list shows it, and nothing is selected to merge
      // again.
      expect(find.text('Contract'), findsOneWidget);
      expect(find.text('Letter'), findsNothing);
      expect(find.byTooltip('Merge selected'), findsNothing);
      expect(instance.mergeRequests, hasLength(1));
    });

    testWidgets('a merge that ends once the user went elsewhere offers to '
        'open the Document', (tester) async {
      final answer = Completer<void>();
      final instance = _paperlessAi()
        ..holdRequest = (request) =>
            request.path.endsWith('/merge') ? answer.future : null;
      await _select(tester, ['Letter', 'Appendix'], instance: instance);
      await _openSheet(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'Title'),
        'Contract',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Merge'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Overview'));
      await tester.pumpAndSettle();
      answer.complete();
      await tester.pumpAndSettle();

      expect(find.text('Documents merged'), findsOneWidget);
      expect(find.byTooltip('More actions'), findsNothing);

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('More actions'), findsOneWidget);
      expect(find.text('Contract'), findsWidgets);
    });

    testWidgets('Open after a merge opens nothing in another Account', (
      tester,
    ) async {
      final answer = Completer<void>();
      final instance =
          FakeInstance(
              version: '4.8.2',
              keys: {
                FakeInstance.validKey: const FakeApiKey(),
                fakeBobApiKey: const FakeApiKey(),
              },
            )
            ..documents = _paperlessAi().documents
            ..holdRequest = (request) =>
                request.path.endsWith('/merge') ? answer.future : null;
      await _select(
        tester,
        ['Letter', 'Appendix'],
        instance: instance,
        store: twoAccountsStore(),
      );
      await _openSheet(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Merge'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Overview'));
      await tester.pumpAndSettle();
      answer.complete();
      await tester.pumpAndSettle();

      await ProviderScope.containerOf(tester.element(find.text('Open')))
          .read(connectionControllerProvider.notifier)
          .switchAccount('b2');
      await _pumpFor(tester, const Duration(milliseconds: 500));
      await tester.tap(find.text('Open'));
      await _pumpFor(tester, const Duration(seconds: 1));

      expect(find.byTooltip('More actions'), findsNothing);
    });

    testWidgets('a merge that was never sent fails and keeps the selection', (
      tester,
    ) async {
      final instance = _paperlessAi();
      await _select(tester, ['Letter', 'Appendix'], instance: instance);
      await _openSheet(tester);
      instance.networkFailure = FakeNetworkFailure.unreachable;
      await tester.tap(find.widgetWithText(FilledButton, 'Merge'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('The Instance could not merge the documents'),
        findsOneWidget,
      );
      expect(find.text('2 selected'), findsOneWidget);
    });

    testWidgets('without the delete scope the Trash option is missing', (
      tester,
    ) async {
      final instance = _paperlessAi(scopes: const {'read', 'write'});
      await _select(tester, ['Letter', 'Appendix'], instance: instance);
      await _openSheet(tester);

      expect(find.text('Merge 2 documents?'), findsOneWidget);
      expect(find.text('Move the originals to the trash'), findsNothing);
    });

    testWidgets('dismissing the sheet merges nothing', (tester) async {
      final instance = _paperlessAi();
      await _select(tester, ['Letter', 'Appendix'], instance: instance);
      await _openSheet(tester);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(instance.mergeRequests, isEmpty);
      expect(find.text('2 selected'), findsOneWidget);
    });

    testWidgets('one selected Document cannot be merged', (tester) async {
      await _select(tester, ['Letter'], instance: _paperlessAi());

      final button = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.merge),
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('a selected Document that is no PDF is told', (tester) async {
      final instance = _paperlessAi(
        documents: const [
          FakeDocument(1, title: 'Letter'),
          FakeDocument(2, title: 'Photo', mimeType: 'image/png'),
        ],
      );
      await _select(tester, ['Letter', 'Photo'], instance: instance);
      await _openSheet(tester);

      expect(find.text('Only PDFs can be merged'), findsOneWidget);
      expect(find.text('Merge 2 documents?'), findsNothing);
    });

    testWidgets('Documents of different Libraries are told', (tester) async {
      final instance = _paperlessAi(
        documents: const [
          FakeDocument(1, title: 'Letter', libraryId: 1),
          FakeDocument(2, title: 'Appendix', libraryId: 2),
        ],
      );
      await _select(tester, ['Letter', 'Appendix'], instance: instance);
      await _openSheet(tester);

      expect(
        find.text('Documents from different libraries cannot be merged'),
        findsOneWidget,
      );
      expect(instance.mergeRequests, isEmpty);
    });

    testWidgets('a selected Document no longer in the list is not left out', (
      tester,
    ) async {
      final instance = _paperlessAi();
      await _select(tester, [
        'Letter',
        'Appendix',
        'Cover',
      ], instance: instance);
      // The list reloads without one of them.
      instance.documents = const [
        FakeDocument(1, title: 'Letter'),
        FakeDocument(2, title: 'Appendix'),
      ];
      ProviderScope.containerOf(tester.element(find.text('Letter')))
          .read(documentInvalidationProvider)
          .documentsAdded();
      await tester.pumpAndSettle();
      expect(find.text('Cover'), findsNothing);
      expect(find.text('3 selected'), findsOneWidget);

      await _openSheet(tester);

      expect(
        find.text(
          'Some selected documents are no longer in the list. Select them '
          'again to merge.',
        ),
        findsOneWidget,
      );
      expect(find.text('Merge 2 documents?'), findsNothing);
      expect(instance.mergeRequests, isEmpty);
    });

    testWidgets('below 4.8.2 Merge is missing', (tester) async {
      await _select(tester, [
        'Letter',
        'Appendix',
      ], instance: _paperlessAi(version: '4.8.1'));

      expect(find.byTooltip('Merge selected'), findsNothing);
    });

    testWidgets('without the write scope Merge is missing', (tester) async {
      await _select(tester, [
        'Letter',
        'Appendix',
      ], instance: _paperlessAi(scopes: const {'read', 'delete'}));

      expect(find.byTooltip('Merge selected'), findsNothing);
    });
  });

  group('Paperless-ngx', () {
    FakeNgxInstance ngxInstance({String version = '3.0.0'}) =>
        FakeNgxInstance(
            version: version,
            apiVersions: version.startsWith('3.') ? {9, 10} : null,
          )
          ..documents = [
            FakeNgxDocument(id: 1, title: 'Letter'),
            FakeNgxDocument(id: 2, title: 'Appendix'),
            FakeNgxDocument(id: 3, title: 'Not mine', owner: 9),
          ];

    testWidgets('3.x: merges without a title field and follows the task', (
      tester,
    ) async {
      final ngx = ngxInstance();
      await _select(tester, ['Letter', 'Appendix'], ngx: ngx);
      await _openSheet(tester);

      // The Instance names the merged Document itself.
      expect(find.widgetWithText(TextField, 'Title'), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, 'Merge'));
      await _pumpFor(tester, const Duration(seconds: 1));

      final merge = ngx.merges.single;
      expect(merge.documents, unorderedEquals([1, 2]));
      expect(merge.metadataDocument, merge.documents.first);
      expect(merge.deleteOriginals, isFalse);
      expect(merge.archiveFallback, isTrue);
      expect(
        find.text(
          'Being merged: the new document appears in the list once the '
          'Instance is done',
        ),
        findsOneWidget,
      );

      ngx.finishTask('merge-1');
      await _pumpFor(tester, const Duration(seconds: 6));
      expect(find.text('Documents merged'), findsOneWidget);
    });

    testWidgets('2.x: merges with bulk_edit', (tester) async {
      final ngx = ngxInstance(version: '2.16.0');
      await _select(tester, ['Letter', 'Appendix'], ngx: ngx);
      await _openSheet(tester);

      await tester.tap(find.widgetWithText(FilledButton, 'Merge'));
      await _pumpFor(tester, const Duration(seconds: 1));

      expect(ngx.bulkEdits.single['method'], 'merge');
      expect(ngx.merges.single.documents, unorderedEquals([1, 2]));
    });

    // Whichever comes first in the list.
    for (final locked in [0, 1]) {
      testWidgets('an original the user may not change (${locked + 1} of 2) '
          'merges without the Trash option', (tester) async {
        final ngx = ngxInstance();
        ngx.documents[locked].userCanChange = false;
        await _select(tester, ['Letter', 'Appendix'], ngx: ngx);
        await _openSheet(tester);

        expect(find.text('Merge 2 documents?'), findsOneWidget);
        expect(find.text('Move the originals to the trash'), findsNothing);
        await tester.tap(find.widgetWithText(FilledButton, 'Merge'));
        await _pumpFor(tester, const Duration(seconds: 1));

        expect(ngx.merges.single.deleteOriginals, isFalse);
        ngx.finishTask('merge-1');
        await _pumpFor(tester, const Duration(seconds: 6));
      });
    }

    testWidgets('trashing Documents of others is refused clearly', (
      tester,
    ) async {
      final ngx = ngxInstance();
      await _select(tester, ['Letter', 'Not mine'], ngx: ngx);
      await _openSheet(tester);

      await tester.tap(find.text('Move the originals to the trash'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Merge'));
      await _pumpFor(tester, const Duration(seconds: 1));

      expect(ngx.merges, isEmpty);
      expect(
        find.textContaining('moving the originals to the trash needs to own'),
        findsOneWidget,
      );
      // The selection stays for another try.
      expect(find.text('2 selected'), findsOneWidget);
    });

    testWidgets('without the right to add Documents Merge is missing', (
      tester,
    ) async {
      final ngx =
          FakeNgxInstance(
              users: [
                FakeNgxUser(
                  id: 3,
                  username: FakeNgxInstance.validUsername,
                  password: FakeNgxInstance.validPassword,
                  token: FakeNgxInstance.validToken,
                  permissions: {
                    for (final p in allNgxDocumentPermissions)
                      if (p != 'add_document') p,
                  },
                ),
              ],
            )
            ..documents = [
              FakeNgxDocument(id: 1, title: 'Letter'),
              FakeNgxDocument(id: 2, title: 'Appendix'),
            ];
      await _select(tester, ['Letter', 'Appendix'], ngx: ngx);

      expect(find.text('2 selected'), findsOneWidget);
      expect(find.byTooltip('Merge selected'), findsNothing);
    });
  });
}
