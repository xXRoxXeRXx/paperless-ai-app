import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

import '../../support/app_shell.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

void main() {
  test('every capabilitiesProvider reader outside lib/core/capabilities/ uses '
      'CurrentCapabilities instead of .value or raw AsyncValue flags', () {
    final forbiddenDirect = RegExp(
      r'capabilitiesProvider\s*\)\s*\.(value|hasValue|isLoading|hasError)\b',
    );
    final forbiddenSelect = RegExp(
      r'capabilitiesProvider\s*\.select\s*\(\s*\(\s*(\w+)\s*\)\s*=>[^)]*\b\1\.(value|hasValue|isLoading|hasError)\b',
    );
    final assignedVar = RegExp(
      r'final\s+(\w+)\s*=\s*_?ref\.(?:watch|read)\s*\(\s*capabilitiesProvider\s*\)\s*;',
    );

    final violations = <String>[];
    final libDir = Directory('lib');
    for (final entity in libDir.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final normalized = entity.path.replaceAll(r'\', '/');
      if (normalized.startsWith('lib/core/capabilities/')) continue;

      final source = entity.readAsStringSync();
      if (!source.contains('capabilitiesProvider')) continue;

      if (forbiddenDirect.hasMatch(source)) {
        violations.add(
          '$normalized: direct .value/raw flag on capabilitiesProvider',
        );
      }
      if (forbiddenSelect.hasMatch(source)) {
        violations.add(
          '$normalized: .select uses .value/raw flag on capabilitiesProvider',
        );
      }
      for (final match in assignedVar.allMatches(source)) {
        final name = match.group(1)!;
        final forbiddenVarUse = RegExp(
          '\\b$name\\.(value|hasValue|isLoading|hasError)\\b',
        );
        if (forbiddenVarUse.hasMatch(source)) {
          violations.add('$normalized: $name uses .value/raw flag');
        }
      }
    }

    expect(violations, isEmpty);
  });

  group('Capabilities UI gating', () {
    const bobKey = 'pai_bbbb2222_B0bB0bB0bB0bB0bB0bB0bB0b';
    final url = InstanceUrl.parse(FakeInstance.baseUrl);
    final annaCredentials = Credentials(
      url: url,
      apiKey: FakeInstance.validKey,
    );
    final bobCredentials = Credentials(url: url, apiKey: bobKey);

    testWidgets(
      'after an Account switch where Capability detection fails, the shell '
      'and Documents screen do not offer functions only the previous Account had',
      (tester) async {
        final instance = FakeInstance();
        instance.keys[bobKey] = const FakeApiKey(username: 'bob');
        final store = FakeCredentialStore(annaCredentials)
          ..accounts = AccountList(
            accounts: [
              Account(
                id: 'anna',
                credentials: annaCredentials,
                username: 'anna',
              ),
              Account(id: 'bob', credentials: bobCredentials, username: 'bob'),
            ],
            activeId: 'anna',
          );

        await pumpTestApp(tester, instance: instance, store: store);

        // Open the Documents tab and confirm Anna's Capabilities are active.
        await tester.tap(find.text('Documents'));
        await tester.pumpAndSettle();
        expect(addDocumentFab, findsOneWidget);
        expect(find.text('All libraries'), findsOneWidget);

        // Fail Capability detection for Bob, then switch to Bob's Account.
        instance.failRequest = (r) =>
            r.uri.path == '/api/libraries' ? 500 : null;
        final container = ProviderScope.containerOf(
          tester.element(find.byType(Scaffold).first),
        );
        await container
            .read(connectionControllerProvider.notifier)
            .switchAccount('bob');
        await tester.pumpAndSettle();

        // Documents screen must not keep Anna's upload FAB or Library chips.
        expect(addDocumentFab, findsNothing);
        expect(find.text('All libraries'), findsNothing);

        // Shell navigation menu must not offer Anna's gated destinations.
        await tester.tap(find.byTooltip('Open navigation menu'));
        await tester.pumpAndSettle();
        expect(find.text('Uploads'), findsNothing);
        expect(find.text('Metadata'), findsNothing);
        expect(find.text('Trash'), findsNothing);
        expect(textOutsideNavigationBar('Share links'), findsNothing);
      },
    );

    testWidgets(
      'a recheck on the same connection does not hide the upload FAB or '
      'Library chips while detection runs',
      (tester) async {
        final instance = FakeInstance();
        final store = FakeCredentialStore(annaCredentials);

        await pumpTestApp(tester, instance: instance, store: store);
        await tester.tap(find.text('Documents'));
        await tester.pumpAndSettle();
        expect(addDocumentFab, findsOneWidget);
        expect(find.text('All libraries'), findsOneWidget);

        // Hold the next /api/session request so recheck stays in flight.
        final hold = Completer<void>();
        instance.holdRequest = (r) =>
            r.uri.path == '/api/session' ? hold.future : null;

        final container = ProviderScope.containerOf(
          tester.element(find.byType(Scaffold).first),
        );
        final recheck = container.read(capabilitiesProvider.notifier).recheck();
        await tester.pump();

        expect(container.read(capabilitiesProvider).detecting, isTrue);
        expect(addDocumentFab, findsOneWidget);
        expect(find.text('All libraries'), findsOneWidget);

        hold.complete();
        await tester.pumpAndSettle();
        await recheck;
        expect(container.read(capabilitiesProvider).detecting, isFalse);
      },
    );
  });
}
