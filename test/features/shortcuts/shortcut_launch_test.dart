import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/scan/camera_permission.dart';
import 'package:paperless_ai/core/shortcuts/app_shortcuts.dart';
import 'package:paperless_ai/features/chat/presentation/archive_chat_screen.dart';
import 'package:paperless_ai/features/documents/presentation/documents_screen.dart';
import 'package:paperless_ai/features/documents/presentation/documents_search_header.dart';

import '../../support/app_shell.dart';
import '../../support/fake_app_lock.dart';
import '../../support/fake_app_shortcuts.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_document_scanner.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

final _archiveChat = find.byType(ArchiveChatScreen);

void main() {
  testWidgets('the Archive Chat Shortcut opens the Archive Chat', (
    tester,
  ) async {
    final shortcuts = FakeAppShortcuts();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      store: FakeCredentialStore(fakeInstanceCredentials),
      shortcuts: shortcuts,
    );

    shortcuts.use(AppShortcut.archiveChat);
    await tester.pumpAndSettle();

    expect(_archiveChat, findsOneWidget);
  });

  testWidgets('a Shortcut that started the app opens its target once '
      'connected', (tester) async {
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      store: FakeCredentialStore(fakeInstanceCredentials),
      shortcuts: FakeAppShortcuts(launchedWith: AppShortcut.archiveChat),
    );

    expect(_archiveChat, findsOneWidget);
  });

  testWidgets('with the app lock on, a Shortcut waits behind the lock and '
      'opens its target only once unlocked', (tester) async {
    final authenticator = FakeDeviceAuthenticator(succeeds: false);
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      store: FakeCredentialStore(fakeInstanceCredentials),
      authenticator: authenticator,
      preferences: await lockedPreferences(),
      shortcuts: FakeAppShortcuts(launchedWith: AppShortcut.archiveChat),
    );

    expect(_lockScreen, findsOneWidget);
    expect(_archiveChat, findsNothing);

    authenticator.succeeds = true;
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();

    expect(_lockScreen, findsNothing);
    expect(_archiveChat, findsOneWidget);
  });

  testWidgets('without an Account a Shortcut is dropped: signing in later '
      'opens the Overview', (tester) async {
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: FakeInstance(),
      shortcuts: FakeAppShortcuts(launchedWith: AppShortcut.archiveChat),
    );
    expect(find.text('Connect to an Instance'), findsOneWidget);

    await _signIn(tester);

    expect(overviewScreen, findsOneWidget);
    expect(_archiveChat, findsNothing);
  });

  testWidgets('the Scan paper Shortcut opens the scanner on the Documents and '
      'uploads the scan', (tester) async {
    final instance = FakeInstance();
    final scanner = FakeDocumentScanner();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: FakeCredentialStore(fakeInstanceCredentials),
      scanner: scanner,
      shortcuts: FakeAppShortcuts(launchedWith: AppShortcut.scanPaper),
    );

    expect(scanner.scans, 1);
    expect(instance.uploads, hasLength(1));
    expect(find.byType(DocumentsScreen), findsOneWidget);
  });

  testWidgets('with the app lock on, the scanner opens only once unlocked', (
    tester,
  ) async {
    final authenticator = FakeDeviceAuthenticator(succeeds: false);
    final scanner = FakeDocumentScanner();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      store: FakeCredentialStore(fakeInstanceCredentials),
      authenticator: authenticator,
      preferences: await lockedPreferences(),
      scanner: scanner,
      shortcuts: FakeAppShortcuts(launchedWith: AppShortcut.scanPaper),
    );

    expect(_lockScreen, findsOneWidget);
    expect(scanner.scans, 0);

    authenticator.succeeds = true;
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();

    expect(scanner.scans, 1);
  });

  testWidgets('a cancelled scan leaves the user on the Documents', (
    tester,
  ) async {
    final instance = FakeInstance();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: FakeCredentialStore(fakeInstanceCredentials),
      scanner: FakeDocumentScanner([null]),
      shortcuts: FakeAppShortcuts(launchedWith: AppShortcut.scanPaper),
    );

    expect(instance.uploads, isEmpty);
    expect(find.byType(DocumentsScreen), findsOneWidget);
  });

  testWidgets('the Search Documents Shortcut opens the Documents with the '
      'search field focused, once', (tester) async {
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      store: FakeCredentialStore(fakeInstanceCredentials),
      shortcuts: FakeAppShortcuts(launchedWith: AppShortcut.searchDocuments),
    );

    expect(find.byType(DocumentsScreen), findsOneWidget);
    expect(_searchFocused(tester), isTrue);

    FocusManager.instance.primaryFocus?.unfocus();
    await openTab(tester, 'Chat');
    await openTab(tester, 'Documents');

    expect(_searchFocused(tester), isFalse);
  });

  testWidgets('Search Documents also focuses the field when the Documents '
      'were open before', (tester) async {
    final shortcuts = FakeAppShortcuts();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      store: FakeCredentialStore(fakeInstanceCredentials),
      shortcuts: shortcuts,
    );
    await openTab(tester, 'Documents');
    await openTab(tester, 'Overview');

    shortcuts.use(AppShortcut.searchDocuments);
    await tester.pumpAndSettle();

    expect(find.byType(DocumentsScreen), findsOneWidget);
    expect(_searchFocused(tester), isTrue);
  });

  testWidgets('a Shortcut used while a dialog is open is ignored', (
    tester,
  ) async {
    final shortcuts = FakeAppShortcuts();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      store: FakeCredentialStore(fakeInstanceCredentials),
      camera: FakeCameraPermission(CameraAccess.notAsked),
      shortcuts: shortcuts,
    );
    shortcuts.use(AppShortcut.scanPaper);
    await tester.pumpAndSettle();
    expect(find.text('Camera access'), findsOneWidget);

    shortcuts.use(AppShortcut.archiveChat);
    await tester.pumpAndSettle();

    expect(find.text('Camera access'), findsOneWidget);
    expect(_archiveChat, findsNothing);
  });
}

/// Whether the keyword search field of the Documents has the focus.
bool _searchFocused(WidgetTester tester) => tester
    .widget<EditableText>(
      find.descendant(
        of: find.byType(DocumentsSearchHeader),
        matching: find.byType(EditableText),
      ),
    )
    .focusNode
    .hasFocus;

final _lockScreen = find.byKey(const Key('appLock.screen'));

/// Signs in to the [FakeInstance] from the start screen.
Future<void> _signIn(WidgetTester tester) async {
  await tester.tap(find.text('Connect to an Instance'));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.widgetWithText(TextField, 'Instance URL'),
    FakeInstance.baseUrl,
  );
  await tester.tap(find.text('Next'));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.widgetWithText(TextField, 'Username'),
    FakeInstance.validUsername,
  );
  await tester.enterText(
    find.widgetWithText(TextField, 'Password'),
    FakeInstance.validPassword,
  );
  final signInButton = find.widgetWithText(FilledButton, 'Sign in');
  await tester.ensureVisible(signInButton);
  await tester.pumpAndSettle();
  await tester.tap(signInButton);
  await tester.pumpAndSettle();
}
