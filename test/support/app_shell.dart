import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/widgets/app_navigation_rail.dart';
import 'package:paperless_ai/features/home/presentation/home_screen.dart';

/// The Overview, while it is on screen.
final overviewScreen = find.byType(HomeScreen);

/// The scrolling list of the Overview, for `scrollUntilVisible`: the
/// search field in its app bar brings a [Scrollable] of its own, so the
/// Overview has more than one.
final overviewList = find
    .descendant(
      of: find.descendant(
        of: overviewScreen,
        matching: find.byType(CustomScrollView),
      ),
      matching: find.byType(Scrollable),
    )
    .first;

/// What holds the App Shell's tabs: the bottom navigation bar, or the
/// navigation rail on a wide screen.
final appShellTabs = find.byWidgetPredicate(
  (widget) => widget is NavigationBar || widget is AppNavigationRail,
);

/// The tab labelled [label] in the navigation bar or rail of the App Shell.
Finder appShellTab(String label) =>
    find.descendant(of: appShellTabs, matching: find.text(label));

/// The text [label] outside the bottom navigation bar, such as a menu
/// entry that shares its label with a tab ("Share links").
Finder textOutsideNavigationBar(String label) => find.byElementPredicate(
  (element) =>
      element.widget is Text &&
      (element.widget as Text).data == label &&
      element.findAncestorWidgetOfExactType<NavigationBar>() == null,
);

/// Switches the App Shell to the tab labelled [label] (Overview,
/// Documents, Chat or Share links, or their German labels).
Future<void> openTab(WidgetTester tester, String label) async {
  await tester.tap(appShellTab(label));
  await tester.pumpAndSettle();
}

/// Opens the entry labelled [label] (Calendar, Metadata, Settings, ...)
/// from the navigation menu.
Future<void> openFromNavigationMenu(WidgetTester tester, String label) async {
  await tester.tap(find.byTooltip('Open navigation menu'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

/// Opens Settings from the navigation menu.
Future<void> openSettings(WidgetTester tester) =>
    openFromNavigationMenu(tester, 'Settings');

/// The FAB menu button for adding Documents (on the Overview and the
/// Documents tab), open or closed.
final addDocumentFab = find.byKey(const Key('add-document-fab'));

/// The area around the open FAB menu that closes it on a tap.
final addDocumentFabBackdrop = find.byKey(
  const Key('add-document-fab-backdrop'),
);

/// Opens the FAB menu for adding Documents on the current screen and taps
/// its action labelled [label] ("Scan document" or "Upload file", or
/// their German labels).
Future<void> openFromAddDocumentFab(WidgetTester tester, String label) async {
  await tester.tap(addDocumentFab);
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

/// Scrolls the Overview to "Recent chats" and opens the past chats
/// through its "See all".
Future<void> openPastChatsFromOverview(WidgetTester tester) async {
  final heading = find.text('Recent chats');
  await tester.scrollUntilVisible(heading, 100, scrollable: overviewList);
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(
      of: find.ancestor(of: heading, matching: find.byType(Row)).first,
      matching: find.text('See all'),
    ),
  );
  await tester.pumpAndSettle();
}
