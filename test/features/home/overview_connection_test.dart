import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/widgets/app_list_item.dart';
import 'package:paperless_ai/core/widgets/app_segmented_list.dart';
import 'package:paperless_ai/core/widgets/app_tonal_icon.dart';

import '../../support/app_shell.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

/// Starts the app already connected to [instance].
Future<void> _startConnected(
  WidgetTester tester,
  FakeInstance instance, {
  Locale locale = const Locale('en'),
}) => pumpTestApp(
  tester,
  locale: locale,
  instance: instance,
  store: FakeCredentialStore(_credentials),
);

void main() {
  testWidgets('connection details live in the Settings tab, not on the '
      'Overview', (tester) async {
    await _startConnected(tester, FakeInstance());

    await tester.scrollUntilVisible(
      find.text('Recent chats'),
      100,
      scrollable: overviewList,
    );
    await tester.pumpAndSettle();
    expect(find.text('Connection details'), findsNothing);
    expect(find.text('Disconnect'), findsNothing);
  });

  testWidgets('a rate limit during the check shows the retry delay', (
    tester,
  ) async {
    final instance = FakeInstance();
    instance.keys[FakeInstance.validKey] = const FakeApiKey(
      rateLimited: true,
      retryAfterSeconds: 12,
    );
    await _startConnected(tester, instance);

    expect(
      find.text('Could not check what this Instance allows'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Too many requests with this API Key. Try again in 12 seconds.',
      ),
      findsOneWidget,
    );
    expect(find.byType(Card), findsNothing);
    final failure = find.widgetWithText(
      AppListItem,
      'Could not check what this Instance allows',
    );
    expect(
      tester
          .widget<AppTonalIcon>(
            find.descendant(of: failure, matching: find.byType(AppTonalIcon)),
          )
          .tone,
      AppIconTone.error,
      reason: 'the failure is a row like on the Instance page',
    );
    expect(
      find.ancestor(of: failure, matching: find.byType(AppListSegment)),
      findsOneWidget,
    );
    expect(find.widgetWithText(AppListItem, 'Check again'), findsOneWidget);

    instance.keys[FakeInstance.validKey] = const FakeApiKey();
    await tester.tap(find.text('Check again').first);
    await tester.pumpAndSettle();

    expect(addDocumentFab, findsOneWidget);
  });
}
