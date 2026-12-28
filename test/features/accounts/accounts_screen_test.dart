import 'dart:async';

import 'package:dio/dio.dart' show DioException, RequestOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/session_info.dart';
import 'package:paperless_ai/core/logging/app_log.dart';
import 'package:paperless_ai/core/widgets/app_list_item.dart';
import 'package:paperless_ai/core/widgets/app_snack_bar.dart';
import 'package:paperless_ai/core/widgets/cover_image.dart';
import 'package:paperless_ai/features/accounts/presentation/accounts_screen.dart';
import 'package:paperless_ai/features/documents/presentation/document_delete.dart';

import '../../support/fake_account_stores.dart';
import '../../support/fake_app_log_store.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

const _bobKey = 'pai_bbbb2222_B0bB0bB0bB0bB0bB0bB0bB0b';

final _url = InstanceUrl.parse(FakeInstance.baseUrl);

/// Two Accounts at the same Instance: Anna (active) and Bob.
FakeCredentialStore _twoAccounts() =>
    FakeCredentialStore()
      ..accounts = AccountList(
        accounts: [
          Account(
            id: 'a1',
            credentials: Credentials(url: _url, apiKey: FakeInstance.validKey),
            username: 'anna',
            displayName: 'Anna Schmidt',
          ),
          Account(
            id: 'b2',
            credentials: Credentials(url: _url, apiKey: _bobKey),
            username: 'bob',
          ),
        ],
        activeId: 'a1',
      );

FakeInstance _instance() => FakeInstance(
  keys: {
    FakeInstance.validKey: const FakeApiKey(
      username: 'anna',
      displayName: 'Anna Schmidt',
    ),
    _bobKey: const FakeApiKey(username: 'bob'),
  },
);

Finder _accountRow(String title) =>
    find.ancestor(of: find.text(title), matching: find.byType(AppListItem));

bool _isSelected(WidgetTester tester, String title) =>
    tester.widget<AppListItem>(_accountRow(title).first).selected;

Future<void> _openAccounts(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Accounts'));
  await tester.pumpAndSettle();
}

/// A log whose writes wait for [gate] once it is set.
class _SlowLogStore extends FakeAppLogStore {
  Completer<void>? gate;

  @override
  Future<void> append(AppLogEntry entry) async {
    await gate?.future;
    await super.append(entry);
  }
}

void main() {
  testWidgets('the avatar opens the Accounts: the active one first and '
      'marked, then the others, and adding one', (tester) async {
    await pumpTestApp(tester, instance: _instance(), store: _twoAccounts());

    await _openAccounts(tester);

    expect(find.text('Accounts'), findsOneWidget);
    expect(_isSelected(tester, 'Anna Schmidt'), isTrue);
    expect(_isSelected(tester, 'bob'), isFalse);
    expect(
      tester.getTopLeft(find.text('Anna Schmidt')).dy,
      lessThan(tester.getTopLeft(find.text('bob')).dy),
    );
    expect(find.text(FakeInstance.baseUrl), findsNWidgets(2));
    expect(find.byIcon(Icons.chevron_right), findsOneWidget);
    expect(find.byIcon(Icons.check), findsNothing);
    expect(find.text('Add account'), findsOneWidget);
    expect(find.text('Settings'), findsNothing);
  });

  testWidgets('a remembered name shows without switching Accounts', (
    tester,
  ) async {
    await pumpTestApp(tester, instance: _instance(), store: _twoAccounts());
    await _openAccounts(tester);
    expect(find.text('bob'), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(AccountsScreen)),
    );
    await container
        .read(connectionControllerProvider.notifier)
        .rememberUser(
          'b2',
          const SessionUser(username: 'bob', displayName: 'Bob Meyer'),
        );
    await tester.pumpAndSettle();

    expect(find.text('Bob Meyer'), findsOneWidget);
    expect(find.text('bob'), findsNothing);
  });

  testWidgets('choosing another Account switches to it and returns to the '
      'Overview', (tester) async {
    final store = _twoAccounts();
    await pumpTestApp(tester, instance: _instance(), store: store);
    await _openAccounts(tester);

    // A message about the Account left goes away with it.
    ScaffoldMessenger.of(tester.element(find.text('bob'))).showSnackBar(
      const SnackBar(content: Text('About Anna'), duration: Duration(days: 1)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('bob'));
    await tester.pumpAndSettle();

    expect(find.text('Accounts'), findsNothing);
    expect(store.accounts.activeId, 'b2');
    expect(find.text('About Anna'), findsNothing);
    await _openAccounts(tester);
    expect(_isSelected(tester, 'bob'), isTrue);
    expect(_isSelected(tester, 'Anna Schmidt'), isFalse);
  });

  testWidgets('a delete cut off by the switch is told after it, naming the '
      'Account left', (tester) async {
    final running = Completer<void>();
    final instance = _instance()
      ..documents = const [FakeDocument(7, title: 'Contract')]
      ..holdRequest = (r) =>
          r.method == 'DELETE' && r.uri.path == '/api/documents/7'
          ? running.future
          : null;
    // As on the device, the request ends the moment the connection closes,
    // while the app still writes the switch to its log.
    final logs = _SlowLogStore();
    await pumpTestApp(
      tester,
      instance: instance,
      store: _twoAccounts(),
      logs: logs,
    );
    await _openAccounts(tester);
    final messenger = ScaffoldMessenger.of(tester.element(find.text('bob')));
    showAppSnackBar(messenger, 'About Anna', duration: const Duration(days: 1));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AccountsScreen)),
    );
    final deleting = container.read(documentDeleterProvider).delete(7);
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      instance.requests.where((r) => r.uri.path == '/api/documents/7'),
      hasLength(1),
    );
    logs.gate = Completer<void>();

    await tester.tap(find.text('bob'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(container.read(activeAccountIdProvider), 'b2');
    running.completeError(
      DioException.connectionError(
        requestOptions: RequestOptions(),
        reason: 'Connection closed',
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(await deleting, isA<DocumentDeleteCutOff>());
    logs.gate!.complete();
    await tester.pumpAndSettle();

    expect(find.byType(AccountsScreen), findsNothing);
    expect(find.text('About Anna'), findsNothing);
    expect(
      find.text(
        'The document in Anna Schmidt may not have been deleted; '
        'check it there.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('adding an Account signs in to an Instance and returns to the '
      'Overview with the new Account active', (tester) async {
    final store = _twoAccounts();
    await pumpTestApp(tester, instance: _instance(), store: store);
    await _openAccounts(tester);

    await tester.tap(find.text('Add account'));
    await tester.pumpAndSettle();
    expect(find.text('Add account'), findsOneWidget);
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
    final submit = find.widgetWithText(FilledButton, 'Sign in');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();

    expect(find.text('Instance URL'), findsNothing);
    expect(store.accounts.accounts, hasLength(3));
    expect(store.accounts.active!.username, FakeInstance.validUsername);
    await _openAccounts(tester);
    expect(_isSelected(tester, FakeInstance.validUsername), isTrue);
  });

  testWidgets('going back from adding an Account keeps the active one', (
    tester,
  ) async {
    final store = _twoAccounts();
    await pumpTestApp(tester, instance: _instance(), store: store);
    await _openAccounts(tester);
    await tester.tap(find.text('Add account'));
    await tester.pumpAndSettle();

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('Accounts'), findsOneWidget);
    expect(store.accounts.activeId, 'a1');
  });

  testWidgets('signing out with another Account on the device continues '
      'with that one instead of the start screen', (tester) async {
    final store = _twoAccounts();
    await pumpTestApp(tester, instance: _instance(), store: store);
    await _openAccounts(tester);
    await tester.tap(find.text('Anna Schmidt'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Sign out'));
    await tester.pumpAndSettle();

    expect(find.text('Connect to an Instance'), findsNothing);
    expect(store.accounts.accounts.single.id, 'b2');
    await _openAccounts(tester);
    expect(_isSelected(tester, 'bob'), isTrue);
  });

  testWidgets('active Account segment keeps segmented corners and preserves '
      'its avatar image after switching to another Account', (tester) async {
    final instance = FakeInstance(
      keys: {
        FakeInstance.validKey: const FakeApiKey(
          username: 'anna',
          displayName: 'Anna Schmidt',
          hasAvatar: true,
        ),
        _bobKey: const FakeApiKey(username: 'bob', hasAvatar: false),
      },
    );
    final store = _twoAccounts();
    final accountStores = FakeAccountStores();
    await pumpTestApp(
      tester,
      instance: instance,
      store: store,
      accountStores: accountStores,
    );
    await tester.pumpAndSettle();

    await _openAccounts(tester);

    // Active segment keeps its segmented corners (16dp top, 4dp bottom) and
    // the ListTile inside does not override them with a different shape.
    final activeSegment = tester.widget<Material>(
      find
          .ancestor(
            of: _accountRow('Anna Schmidt'),
            matching: find.byType(Material),
          )
          .first,
    );
    final radius =
        (activeSegment.shape! as RoundedRectangleBorder).borderRadius
            as BorderRadius;
    expect(radius.topLeft, const Radius.circular(16));
    expect(radius.bottomLeft, const Radius.circular(4));
    final activeTile = tester.widget<ListTile>(
      find.descendant(
        of: _accountRow('Anna Schmidt'),
        matching: find.byType(ListTile),
      ),
    );
    expect(activeTile.shape, isNull);

    // Anna's avatar is shown while active.
    CircleAvatar avatarOf(String name) => tester.widget<CircleAvatar>(
      find.descendant(
        of: _accountRow(name),
        matching: find.byType(CircleAvatar),
      ),
    );
    expect(avatarOf('Anna Schmidt').backgroundImage, isA<CoverImage>());
    expect(avatarOf('bob').backgroundImage, isNull);

    // Switch to Bob, then reopen Accounts: Anna still shows her avatar image.
    await tester.tap(find.text('bob'));
    await tester.pumpAndSettle();
    await _openAccounts(tester);

    expect(_isSelected(tester, 'bob'), isTrue);
    expect(avatarOf('Anna Schmidt').backgroundImage, isA<CoverImage>());
    expect(avatarOf('bob').backgroundImage, isNull);
  });
}
