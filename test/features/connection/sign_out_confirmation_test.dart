import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/l10n/generated/app_localizations.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

/// Anna's Account, signed in with [keyOrigin].
FakeCredentialStore _annaWith(KeyOrigin keyOrigin) =>
    FakeCredentialStore()
      ..accounts = AccountList(
        accounts: [
          Account(
            id: 'a1',
            credentials: Credentials(
              url: InstanceUrl.parse(FakeInstance.baseUrl),
              apiKey: FakeInstance.validKey,
              keyOrigin: keyOrigin,
            ),
            username: 'anna',
          ),
        ],
        activeId: 'a1',
      );

/// Opens the sign-out confirmation from the Accounts, in [locale].
Future<AppLocalizations> _openSignOut(
  WidgetTester tester,
  Locale locale,
  KeyOrigin keyOrigin,
) async {
  final l10n = lookupAppLocalizations(locale);
  await pumpTestApp(
    tester,
    locale: locale,
    instance: FakeInstance(),
    store: _annaWith(keyOrigin),
  );
  await tester.tap(find.byTooltip(l10n.accountsTitle));
  await tester.pumpAndSettle();
  await tester.tap(find.text('anna'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(l10n.disconnectButton));
  await tester.pumpAndSettle();
  return l10n;
}

void main() {
  for (final locale in const [Locale('en'), Locale('de')]) {
    testWidgets('signing out of an Account with a pasted API Key says that '
        'the key stays valid on the Instance (${locale.languageCode})', (
      tester,
    ) async {
      final l10n = await _openSignOut(tester, locale, KeyOrigin.pasted);

      expect(find.text(l10n.disconnectConfirmBodyPastedKey), findsOneWidget);
      expect(find.text(l10n.disconnectConfirmBody), findsNothing);
    });
  }

  testWidgets('signing out of an Account with an issued API Key keeps the '
      'usual confirmation', (tester) async {
    final l10n = await _openSignOut(
      tester,
      const Locale('en'),
      KeyOrigin.issued,
    );

    expect(find.text(l10n.disconnectConfirmBody), findsOneWidget);
    expect(find.text(l10n.disconnectConfirmBodyPastedKey), findsNothing);
  });

  test('the pasted-key confirmation names where to revoke the key', () {
    expect(
      lookupAppLocalizations(const Locale('en')).disconnectConfirmBodyPastedKey,
      contains('Settings, API keys'),
    );
    expect(
      lookupAppLocalizations(const Locale('de')).disconnectConfirmBodyPastedKey,
      contains('Einstellungen, API-Schlüssel'),
    );
  });
}
