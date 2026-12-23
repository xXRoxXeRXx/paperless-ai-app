import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/home_widget/home_widget.dart';
import 'package:paperless_ai/core/shortcuts/app_shortcuts.dart';
import 'package:paperless_ai/features/chat/presentation/archive_chat_screen.dart';
import 'package:paperless_ai/features/documents/presentation/documents_screen.dart';

import '../../support/app_shell.dart';
import '../../support/fake_app_lock.dart';
import '../../support/fake_app_shortcuts.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_document_picker.dart';
import '../../support/fake_document_scanner.dart';
import '../../support/fake_home_widget.dart';
import '../../support/fake_instance.dart';
import '../../support/sign_in.dart';
import '../../support/test_app.dart';

final _archiveChat = find.byType(ArchiveChatScreen);
final _lockScreen = find.byKey(const Key('appLock.screen'));

void main() {
  group('what the Widget shows', () {
    testWidgets('a connected Account that may do everything gets all four '
        'buttons; the app icon keeps its three Shortcuts', (tester) async {
      final widget = FakeHomeWidget();
      final shortcuts = FakeAppShortcuts();

      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        store: FakeCredentialStore(fakeInstanceCredentials),
        shortcuts: shortcuts,
        homeWidget: widget,
      );

      expect(widget.titles, [
        'Scan paper',
        'Upload file',
        'Search documents',
        'Archive Chat',
      ]);
      expect(widget.content!.openAppTitle, 'Open app');
      expect(shortcuts.titles, [
        'Scan paper',
        'Search documents',
        'Archive Chat',
      ]);
    });

    testWidgets('the buttons follow the app language', (tester) async {
      final widget = FakeHomeWidget();

      await pumpTestApp(
        tester,
        locale: const Locale('de'),
        store: FakeCredentialStore(fakeInstanceCredentials),
        homeWidget: widget,
      );

      expect(widget.titles, [
        'Papier scannen',
        'Datei hochladen',
        'Dokumente durchsuchen',
        'Archiv-Chat',
      ]);
      expect(widget.content!.openAppTitle, 'App öffnen');
    });

    testWidgets('without upload and Archive Chat only Search is offered', (
      tester,
    ) async {
      final widget = FakeHomeWidget();
      final readOnly = {...FakeApiKey.allScopes}..remove('upload');

      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: FakeInstance(
          ragEnabled: false,
          keys: {FakeInstance.validKey: FakeApiKey(scopes: readOnly)},
        ),
        store: FakeCredentialStore(fakeInstanceCredentials),
        homeWidget: widget,
      );

      expect(widget.titles, ['Search documents']);
    });

    testWidgets('signed out, the Widget offers only Open app', (tester) async {
      final widget = FakeHomeWidget();

      await pumpTestApp(tester, locale: const Locale('en'), homeWidget: widget);

      expect(widget.content!.actions, isEmpty);
      expect(widget.content!.openAppTitle, 'Open app');
    });

    testWidgets('signing out rewrites the Widget to Open app', (tester) async {
      final widget = FakeHomeWidget();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        store: FakeCredentialStore(fakeInstanceCredentials),
        homeWidget: widget,
      );
      expect(widget.titles, isNotEmpty);

      await signOutFromAccounts(tester);

      expect(widget.content!.actions, isEmpty);
    });

    testWidgets('switching Account rewrites the Widget for its Capabilities', (
      tester,
    ) async {
      final widget = FakeHomeWidget();
      final readOnly = {...FakeApiKey.allScopes}..remove('upload');
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: FakeInstance(
          keys: {
            FakeInstance.validKey: const FakeApiKey(username: 'anna'),
            fakeBobApiKey: FakeApiKey(username: 'bob', scopes: readOnly),
          },
        ),
        store: twoAccountsStore(),
        homeWidget: widget,
      );
      expect(widget.titles, contains('Upload file'));

      await tester.tap(find.byTooltip('Accounts'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('bob'));
      await tester.pumpAndSettle();

      expect(widget.titles, ['Search documents', 'Archive Chat']);
    });

    testWidgets('the Widget is written again only when its content changes', (
      tester,
    ) async {
      final widget = FakeHomeWidget();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        store: FakeCredentialStore(fakeInstanceCredentials),
        homeWidget: widget,
      );
      final writes = widget.writes;

      await openTab(tester, 'Documents');
      await openTab(tester, 'Overview');

      expect(widget.writes, writes);
    });
  });

  group('a Widget button', () {
    testWidgets('Archive Chat opens the Archive Chat', (tester) async {
      final widget = FakeHomeWidget();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        store: FakeCredentialStore(fakeInstanceCredentials),
        homeWidget: widget,
      );

      widget.tapAction(AppShortcut.archiveChat);
      await tester.pumpAndSettle();

      expect(_archiveChat, findsOneWidget);
    });

    testWidgets('Scan paper that started the app opens the scanner and '
        'uploads the scan, like the Shortcut', (tester) async {
      final instance = FakeInstance();
      final scanner = FakeDocumentScanner();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: FakeCredentialStore(fakeInstanceCredentials),
        scanner: scanner,
        homeWidget: FakeHomeWidget(
          launchedWith: homeWidgetLink(AppShortcut.scanPaper).toString(),
        ),
      );

      expect(scanner.scans, 1);
      expect(instance.uploads, hasLength(1));
      expect(find.byType(DocumentsScreen), findsOneWidget);
    });

    testWidgets('Upload file opens the file picker on the Documents and '
        'uploads the chosen file', (tester) async {
      final instance = FakeInstance();
      final picker = FakeDocumentPicker();
      final widget = FakeHomeWidget();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: FakeCredentialStore(fakeInstanceCredentials),
        picker: picker,
        homeWidget: widget,
      );

      widget.tapAction(AppShortcut.uploadFile);
      await tester.pumpAndSettle();

      expect(picker.opened, 1);
      expect(instance.uploads, hasLength(1));
      expect(find.byType(DocumentsScreen), findsOneWidget);
    });

    testWidgets('Upload file does not open the picker without the upload '
        'Capability', (tester) async {
      final instance = FakeInstance();
      instance.keys[FakeInstance.validKey] = const FakeApiKey(
        scopes: {'read', 'write', 'delete', 'metadata', 'chat'},
      );
      final picker = FakeDocumentPicker();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: FakeCredentialStore(fakeInstanceCredentials),
        picker: picker,
        homeWidget: FakeHomeWidget(
          launchedWith: homeWidgetLink(AppShortcut.uploadFile).toString(),
        ),
      );

      expect(picker.opened, 0);
      expect(find.byType(DocumentsScreen), findsOneWidget);
    });

    testWidgets('with the app lock on, a button opens its target only once '
        'unlocked', (tester) async {
      final picker = FakeDocumentPicker();
      int? picksWhileLocked;
      final authenticator = FakeDeviceAuthenticator()
        ..whilePrompting = () async => picksWhileLocked = picker.opened;
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        store: FakeCredentialStore(fakeInstanceCredentials),
        authenticator: authenticator,
        preferences: await lockedPreferences(),
        picker: picker,
        homeWidget: FakeHomeWidget(
          launchedWith: homeWidgetLink(AppShortcut.uploadFile).toString(),
        ),
      );

      expect(picksWhileLocked, 0);
      expect(picker.opened, 1);
      expect(_lockScreen, findsNothing);
    });

    testWidgets('a cancelled unlock drops the button: unlocking later opens '
        'the app where it was', (tester) async {
      final authenticator = FakeDeviceAuthenticator(succeeds: false);
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        store: FakeCredentialStore(fakeInstanceCredentials),
        authenticator: authenticator,
        preferences: await lockedPreferences(),
        homeWidget: FakeHomeWidget(
          launchedWith: homeWidgetLink(AppShortcut.archiveChat).toString(),
        ),
      );
      expect(_lockScreen, findsOneWidget);

      authenticator.succeeds = true;
      await tester.tap(find.text('Unlock'));
      await tester.pumpAndSettle();

      expect(overviewScreen, findsOneWidget);
      expect(_archiveChat, findsNothing);
    });

    testWidgets('Open app and unknown links only open the app', (tester) async {
      final widget = FakeHomeWidget(
        launchedWith: homeWidgetLink(null).toString(),
      );
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        store: FakeCredentialStore(fakeInstanceCredentials),
        homeWidget: widget,
      );
      expect(overviewScreen, findsOneWidget);

      widget.tap(
        'io.github.xxroxxerxx.paperlessai.widget://open/archiveChat?x=1',
      );
      await tester.pumpAndSettle();

      expect(overviewScreen, findsOneWidget);
      expect(_archiveChat, findsNothing);
    });
  });
}
