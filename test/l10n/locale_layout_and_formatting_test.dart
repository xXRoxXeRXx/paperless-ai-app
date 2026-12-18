import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/features/documents/data/document_metadata.dart';
import 'package:paperless_ai/features/documents/presentation/custom_field_format.dart';
import 'package:paperless_ai/l10n/generated/app_localizations.dart';

import '../support/app_shell.dart';
import '../support/fake_credential_store.dart';
import '../support/fake_instance.dart';
import '../support/test_app.dart';

const _newLocales = <Locale>[
  Locale('fr'),
  Locale('es'),
  Locale('it'),
  Locale('nl'),
  Locale('pl'),
  Locale('pt', 'BR'),
  Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
  Locale('ja'),
];

void main() {
  group('date and amount formatting in every new locale', () {
    for (final locale in _newLocales) {
      final tag = locale.toLanguageTag();

      test('formats dates, numbers and amounts for $tag', () async {
        await initializeDateFormatting(tag);
        final sampleDate = DateTime(2026, 10, 3, 14, 35, 9);

        expect(DateFormat.yMMMd(tag).format(sampleDate), isNotEmpty);
        expect(DateFormat.MMMd(tag).format(sampleDate), isNotEmpty);
        expect(DateFormat.yMMMM(tag).format(sampleDate), isNotEmpty);
        expect(DateFormat.MMM(tag).format(sampleDate), isNotEmpty);
        expect(DateFormat.Hms(tag).format(sampleDate), isNotEmpty);

        final monetaryField = const CustomFieldDefinition(
          id: 1,
          name: 'Amount',
          dataType: 'monetary',
          defaultCurrency: 'EUR',
        );
        final numberField = const CustomFieldDefinition(
          id: 2,
          name: 'Total',
          dataType: 'float',
        );
        final dateField = const CustomFieldDefinition(
          id: 3,
          name: 'Due',
          dataType: 'date',
        );

        final amount = formatCustomFieldValue(
          monetaryField,
          'EUR1234.50',
          locale: tag,
          yes: 'Yes',
          no: 'No',
        );
        final number = formatCustomFieldValue(
          numberField,
          1234.5,
          locale: tag,
          yes: 'Yes',
          no: 'No',
        );
        final date = formatCustomFieldValue(
          dateField,
          '2026-10-03',
          locale: tag,
          yes: 'Yes',
          no: 'No',
        );

        expect(amount, isNotNull);
        expect(amount, isNotEmpty);
        expect(number, isNotNull);
        expect(number, isNotEmpty);
        expect(date, isNotNull);
        expect(date, isNotEmpty);

        // Verify regional/script tags format in their own locale rather than
        // falling back to English.
        if (tag == 'pt-BR') {
          expect(date!.toLowerCase(), contains('out'));
          expect(amount, contains(',50'));
        } else if (tag == 'zh-Hans') {
          expect(date, contains('2026年10月3日'));
          expect(amount, contains('1,234.50'));
        }
      });
    }
  });

  group(
    'key screens render without overflow at phone width and 1.3x text scale',
    () {
      for (final locale in _newLocales) {
        final tag = locale.toLanguageTag();

        testWidgets(
          'renders Overview, Documents, Document details and Settings in $tag',
          (tester) async {
            tester.view.physicalSize = const Size(360, 780);
            tester.view.devicePixelRatio = 1;
            tester.platformDispatcher.textScaleFactorTestValue = 1.3;
            addTearDown(() {
              tester.view.reset();
              tester.platformDispatcher.clearTextScaleFactorTestValue();
            });

            final instance = FakeInstance()
              ..documents = [
                const FakeDocument(
                  1,
                  title: 'Electricity invoice October 2026',
                  created: '2026-10-03',
                  customFields: {1: 'EUR1234.50', 2: '2026-10-15'},
                ),
              ]
              ..customFields = const [
                FakeCustomField(
                  1,
                  'Amount',
                  'monetary',
                  defaultCurrency: 'EUR',
                ),
                FakeCustomField(2, 'Due date', 'date'),
              ];

            final l10n = lookupAppLocalizations(locale);
            await pumpTestApp(
              tester,
              locale: locale,
              instance: instance,
              store: FakeCredentialStore(fakeInstanceCredentials),
            );

            // 1. Overview
            expect(find.text(l10n.navOverview), findsWidgets);
            expect(tester.takeException(), isNull);

            // 2. Documents list
            await openTab(tester, l10n.navDocuments);
            expect(
              find.text('Electricity invoice October 2026'),
              findsOneWidget,
            );
            expect(tester.takeException(), isNull);

            // 3. Document details (including Custom Fields)
            await tester.tap(find.text('Electricity invoice October 2026'));
            await tester.pumpAndSettle();
            expect(find.text('Electricity invoice October 2026'), findsWidgets);
            expect(tester.takeException(), isNull);

            // Navigate back to shell and open Settings
            await tester.tap(find.byType(BackButton));
            await tester.pumpAndSettle();

            // 4. Settings and Appearance sheet (exercises AppButtonGroup)
            await tester.tap(find.byTooltip(l10n.navMenuOpen));
            await tester.pumpAndSettle();
            await tester.tap(find.text(l10n.settingsTitle));
            await tester.pumpAndSettle();
            expect(find.text(l10n.settingsTitle), findsWidgets);
            expect(tester.takeException(), isNull);

            await tester.scrollUntilVisible(
              find.text(l10n.themeSectionTitle),
              200,
            );
            await tester.pumpAndSettle();
            await tester.tap(find.text(l10n.themeSectionTitle));
            await tester.pumpAndSettle();
            expect(find.text(l10n.themeModeDark), findsOneWidget);
            expect(tester.takeException(), isNull);
          },
        );
      }
    },
  );
}
