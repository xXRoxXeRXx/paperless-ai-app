import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/theme/app_tokens.dart';
import 'package:paperless_ai/core/widgets/app_navigation_rail.dart';
import 'package:paperless_ai/features/documents/presentation/document_detail_screen.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../support/app_shell.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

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
    store: FakeCredentialStore(fakeInstanceCredentials),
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
      of: find.descendant(
        of: find.byKey(const ValueKey('document-list'), skipOffstage: false),
        matching: find.byType(CustomScrollView, skipOffstage: false),
        skipOffstage: false,
      ),
      matching: find.byType(Scrollable, skipOffstage: false),
      skipOffstage: false,
    )
    .first;

double _listOffset(WidgetTester tester) =>
    tester.state<ScrollableState>(_list).position.pixels;

void main() {
  group('on a tablet', () {
    testWidgets('each pane pads for system bars at its outer side only', (
      tester,
    ) async {
      const sides = FakeViewPadding(left: 30, right: 48);
      tester.view
        ..padding = sides
        ..viewPadding = sides;
      await _openDocuments(tester, _instanceWith(3), size: _tabletLandscape);
      await tester.tap(find.text('Document 2'));
      await tester.pumpAndSettle();

      // The navigation rail pads for the bar at its side, the list does not.
      final rail = tester.getRect(find.byType(AppNavigationRail));
      expect(rail.left, 0);
      expect(
        tester.getRect(find.byTooltip('Open navigation menu')).center.dx,
        (sides.left + rail.right) / 2,
      );
      final list = tester.getRect(_list);
      expect(list.left, rail.right);
      expect(list.right, rail.right + AppBreakpoints.listPaneWidth);
      final viewer = tester.getRect(find.byType(PdfViewer));
      expect(viewer.left, lessThan(list.right + sides.left));
      expect(viewer.right, _tabletLandscape.width - sides.right);
    });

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

    testWidgets('the Document beside the list fills its side, with the '
        'Details in a sheet from its app bar', (tester) async {
      await _openDocuments(tester, _instanceWith(3), size: _tabletLandscape);

      await tester.tap(find.text('Document 2'));
      await tester.pumpAndSettle();

      final file = tester.getRect(find.byType(PdfViewer));
      expect(file.right, _tabletLandscape.width);
      expect(find.byType(SegmentedButton<Object>), findsNothing);

      await tester.tap(find.byTooltip('Details'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Document ID'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('says so beside the list while no Document is open', (
      tester,
    ) async {
      await _openDocuments(tester, _instanceWith(3), size: _tabletLandscape);

      expect(find.text('Document 1'), findsOneWidget);
      expect(find.text('No document open'), findsOneWidget);
    });

    testWidgets('opening another Document replaces the one beside the list', (
      tester,
    ) async {
      await _openDocuments(tester, _instanceWith(3), size: _tabletLandscape);

      await tester.tap(find.text('Document 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Document 3'));
      await tester.pumpAndSettle();

      expect(find.byType(PdfViewer), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppBar).last,
          matching: find.text('Document 3'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('opening another Document closes an open in-PDF search bar', (
      tester,
    ) async {
      await _openDocuments(tester, _instanceWith(3), size: _tabletLandscape);

      await tester.tap(find.text('Document 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Search in document'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('pdf-search-bar')), findsOneWidget);

      await tester.tap(find.text('Document 2'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('pdf-search-bar')), findsNothing);
    });
  });

  group('on a tablet, the list marks', () {
    bool marked(WidgetTester tester, String title) => tester
        .widget<ListTile>(
          find.ancestor(of: find.text(title), matching: find.byType(ListTile)),
        )
        .selected;

    testWidgets('the opened Document', (tester) async {
      await _openDocuments(tester, _instanceWith(3), size: _tabletLandscape);

      await tester.tap(find.text('Document 2'));
      await tester.pumpAndSettle();

      expect(marked(tester, 'Document 2'), isTrue);
      expect(marked(tester, 'Document 1'), isFalse);
    });
  });

  group('on a phone', () {
    testWidgets('the opened Document takes the place of the list and back '
        'returns to it', (tester) async {
      await _openDocuments(tester, _instanceWith(3), size: _phone);

      await tester.tap(find.text('Document 2'));
      await tester.pumpAndSettle();

      expect(find.byType(PdfViewer), findsOneWidget);
      expect(find.text('Document 1'), findsNothing);

      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.byType(PdfViewer), findsNothing);
      expect(find.text('Document 1'), findsOneWidget);
      expect(find.text('No document open'), findsNothing);
    });

    testWidgets('the opened Document is pushed as a page of its own, and '
        'system back closes it', (tester) async {
      await _openDocuments(tester, _instanceWith(3), size: _phone);

      await tester.tap(find.text('Document 2'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Mid-transition the list still shows below the incoming page.
      expect(find.text('Document 1'), findsOneWidget);
      expect(find.byType(PdfViewer), findsOneWidget);
      final detailRoute = ModalRoute.of(tester.element(find.byType(PdfViewer)));
      expect(detailRoute, isA<PageRoute<void>>());
      expect(
        detailRoute,
        isNot(ModalRoute.of(tester.element(find.text('Document 1')))),
      );
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(PdfViewer), findsNothing);
      expect(find.text('Document 1'), findsOneWidget);
    });

    testWidgets('on iOS a swipe from the left edge closes the opened '
        'Document', (tester) async {
      await _openDocuments(tester, _instanceWith(3), size: _phone);
      await tester.tap(find.text('Document 2'));
      await tester.pumpAndSettle();

      await tester.dragFrom(const Offset(5, 300), const Offset(300, 0));
      await tester.pumpAndSettle();

      expect(find.byType(PdfViewer), findsNothing);
      expect(find.text('Document 1'), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('the list is a tab: no back, another tab leaves it', (
      tester,
    ) async {
      await _openDocuments(tester, _instanceWith(3), size: _phone);
      expect(find.byTooltip('Back'), findsNothing);

      await openTab(tester, 'Overview');

      // Only the tab label is left of the Documents list; the Overview
      // may preview Document 1 among its recent Documents.
      expect(find.text('Documents'), findsOneWidget);
      expect(overviewScreen, findsOneWidget);
    });
  });

  testWidgets('list and Document sit side by side from a window of 840dp on, '
      'though the navigation rail takes some of it', (tester) async {
    await _openDocuments(
      tester,
      _instanceWith(3),
      size: const Size(AppBreakpoints.expanded, 390),
    );
    await tester.tap(find.text('Document 2'));
    await tester.pumpAndSettle();

    expect(find.text('Document 1'), findsOneWidget);
    // The test font is wider than the real one, and so is the rail.
    final rail = tester.getRect(find.byType(AppNavigationRail));
    expect(
      tester.getSize(_list).width,
      (AppBreakpoints.expanded - rail.right) / 2,
    );
    expect(tester.getSize(find.byType(PdfViewer)).width, greaterThan(350));

    await _resize(tester, const Size(AppBreakpoints.expanded - 1, 390));
    expect(find.text('Document 1'), findsNothing);
    expect(find.byType(PdfViewer), findsOneWidget);
  });

  testWidgets('with cutouts at both sides of a phone in landscape the list '
      'leaves the Document half of the room', (tester) async {
    const sides = FakeViewPadding(left: 59, right: 59);
    tester.view
      ..padding = sides
      ..viewPadding = sides;
    await _openDocuments(tester, _instanceWith(3), size: const Size(880, 393));
    await tester.tap(find.text('Document 2'));
    await tester.pumpAndSettle();

    final rail = tester.getRect(find.byType(AppNavigationRail));
    expect(tester.getSize(_list).width, (880 - rail.right) / 2);
    expect(find.byTooltip('Details'), findsOneWidget);
    // The title keeps its share of what the cutout leaves of the app bar.
    final bar = tester.getRect(
      find.descendant(
        of: find.byType(DocumentDetailScreen),
        matching: find.byType(NavigationToolbar),
      ),
    );
    expect(bar.right, 880 - sides.right);
    final actions = find.descendant(
      of: find.descendant(
        of: find.byType(DocumentDetailScreen),
        matching: find.byType(NavigationToolbar),
      ),
      matching: find.byType(IconButton),
    );
    expect(
      tester.getRect(actions.first).left - bar.left,
      greaterThanOrEqualTo(bar.width * 0.4),
    );
    expect(tester.takeException(), isNull);
  });

  group('rotating', () {
    testWidgets('a tablet to portrait and back keeps the opened Document and '
        'the scroll position', (tester) async {
      await _openDocuments(tester, _instanceWith(20), size: _tabletLandscape);
      await tester.drag(_list, const Offset(0, -300));
      await tester.pumpAndSettle();
      final offset = _listOffset(tester);
      expect(offset, greaterThan(0));
      await tester.tap(find.text('Document 8'));
      await tester.pumpAndSettle();

      await _resize(tester, _tabletPortrait);

      expect(find.byType(PdfViewer), findsOneWidget);
      expect(find.text('Document 7'), findsNothing);
      expect(_listOffset(tester), offset);

      await _resize(tester, _tabletLandscape);

      expect(find.byType(PdfViewer), findsOneWidget);
      expect(find.text('Document 7'), findsOneWidget);
      expect(_listOffset(tester), offset);
    });

    testWidgets('to a wide screen while a Document is open shows it beside '
        'the list', (tester) async {
      await _openDocuments(tester, _instanceWith(3), size: _tabletPortrait);
      await tester.tap(find.text('Document 2'));
      await tester.pumpAndSettle();

      await _resize(tester, _tabletLandscape);

      expect(find.text('Document 1'), findsOneWidget);
      expect(find.byType(PdfViewer), findsOneWidget);
    });

    testWidgets('back on a narrow screen after rotating closes the Document, '
        'not the list', (tester) async {
      await _openDocuments(tester, _instanceWith(3), size: _tabletLandscape);
      await tester.tap(find.text('Document 2'));
      await tester.pumpAndSettle();
      await _resize(tester, _tabletPortrait);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await _resize(tester, _tabletLandscape);

      expect(find.text('Document 1'), findsOneWidget);
      expect(find.text('No document open'), findsOneWidget);
    });
  });
}
