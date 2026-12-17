import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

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

const _options = [
  {'id': 'a1', 'label': 'Open'},
  {'id': 'b2', 'label': 'Settled'},
];

/// A Built-in Archive whose Library 1 (writable) has a field of every
/// type; "Invoice" carries some of them, "Family letter" lies in the
/// read-only Library 3.
FakeInstance _builtIn() => FakeInstance()
  ..customFields = const [
    FakeCustomField(1, 'Reference', 'string', libraryId: 1),
    FakeCustomField(2, 'Remarks', 'longtext', libraryId: 1),
    FakeCustomField(3, 'Pages', 'integer', libraryId: 1),
    FakeCustomField(4, 'Rate', 'float', libraryId: 1),
    FakeCustomField(
      5,
      'Amount',
      'monetary',
      defaultCurrency: 'EUR',
      libraryId: 1,
    ),
    FakeCustomField(6, 'Due', 'date', libraryId: 1),
    FakeCustomField(7, 'Paid', 'boolean', libraryId: 1),
    FakeCustomField(8, 'Portal', 'url', libraryId: 1),
    FakeCustomField(
      9,
      'Status',
      'select',
      selectOptions: _options,
      libraryId: 1,
    ),
    FakeCustomField(10, 'Related', 'documentlink', libraryId: 1),
    FakeCustomField(11, 'Sender', 'string', libraryId: 3),
  ]
  ..documents = const [
    FakeDocument(
      1,
      title: 'Invoice',
      customFields: {
        1: 'R-1',
        2: 'First line',
        3: 3,
        4: 1.5,
        5: 'EUR10.00',
        6: '2027-01-31',
        7: false,
        8: 'https://example.com',
        9: 'a1',
        10: [2],
      },
    ),
    FakeDocument(2, title: 'Receipt'),
    FakeDocument(
      3,
      title: 'Family letter',
      libraryId: 3,
      customFields: {11: 'Grandma'},
    ),
  ];

FakeNgxInstance _ngx() => FakeNgxInstance()
  ..customFields = const [
    FakeNgxItem(id: 1, name: 'Reference', dataType: 'string'),
    FakeNgxItem(
      id: 5,
      name: 'Amount',
      dataType: 'monetary',
      extraData: {'default_currency': 'EUR'},
    ),
    FakeNgxItem(id: 7, name: 'Paid', dataType: 'boolean'),
    FakeNgxItem(
      id: 9,
      name: 'Status',
      dataType: 'select',
      extraData: {'select_options': _options},
    ),
  ]
  ..documents = [
    FakeNgxDocument(
      id: 1,
      title: 'Invoice',
      customFields: [
        {'field': 1, 'value': 'R-1'},
        {'field': 7, 'value': false},
      ],
    ),
  ];

Future<void> _openEditSheet(
  WidgetTester tester,
  String title, {
  FakeInstance? instance,
  FakeNgxInstance? ngx,
}) async {
  tester.view.physicalSize = Size(
    tester.view.physicalSize.width,
    tester.view.physicalSize.height * 4,
  );
  addTearDown(tester.view.resetPhysicalSize);
  await pumpTestApp(
    tester,
    locale: const Locale('en'),
    instance: instance,
    httpAdapter: ngx,
    store: FakeCredentialStore(ngx == null ? _aiCredentials : _ngxCredentials),
  );
  await tester.tap(find.text('Documents'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(title));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('More actions'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Edit details'));
  await tester.pumpAndSettle();
}

/// Types [text] as the new value of the field [name] and confirms it.
Future<void> _type(WidgetTester tester, String name, String text) async {
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
  await tester.enterText(find.widgetWithText(TextField, 'Value'), text);
  await tester.tap(find.text('Done'));
  await tester.pumpAndSettle();
}

/// Picks [option] for the field [name] in its picker.
Future<void> _choose(WidgetTester tester, String name, String option) async {
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.tap(find.text('Done'));
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.text('Save'));
  await tester.pumpAndSettle();
}

ListTile _row(WidgetTester tester, String title) => tester.widget<ListTile>(
  find.ancestor(of: find.text(title), matching: find.byType(ListTile)).first,
);

void main() {
  group('Paperless-AI', () {
    testWidgets('every type is edited with its input and sent as text', (
      tester,
    ) async {
      final instance = _builtIn();
      await _openEditSheet(tester, 'Invoice', instance: instance);

      expect(find.text('Custom fields'), findsOneWidget);
      expect(find.text('€10.00'), findsOneWidget);

      await _type(tester, 'Reference', 'R-2');
      await _type(tester, 'Remarks', 'Line one\nLine two');
      await _type(tester, 'Pages', '12');
      await _type(tester, 'Rate', '2,5');
      await _type(tester, 'Amount', '12.5');
      await _type(tester, 'Portal', 'https://example.com/b');
      await _choose(tester, 'Paid', 'Yes');
      await _choose(tester, 'Status', 'Settled');
      await tester.tap(find.text('Due'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('15'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.text('€12.50'), findsOneWidget);
      expect(find.text('Settled'), findsOneWidget);
      await _save(tester);

      expect(instance.documentEditRequests.single, {
        'customFields': [
          {'field_name': 'Reference', 'value': 'R-2'},
          {'field_name': 'Remarks', 'value': 'Line one\nLine two'},
          {'field_name': 'Pages', 'value': '12'},
          {'field_name': 'Rate', 'value': '2.5'},
          {'field_name': 'Amount', 'value': 'EUR12.50'},
          {'field_name': 'Due', 'value': '2027-01-15'},
          {'field_name': 'Paid', 'value': 'true'},
          {'field_name': 'Portal', 'value': 'https://example.com/b'},
          {'field_name': 'Status', 'value': 'Settled'},
        ],
      });
      expect(find.text('Changes saved.'), findsOneWidget);
    });

    testWidgets('an input refuses a value the Instance would not take', (
      tester,
    ) async {
      await _openEditSheet(tester, 'Invoice', instance: _builtIn());

      await _type(tester, 'Portal', 'example.com');
      expect(
        find.text('Enter a full link, such as https://example.com.'),
        findsOneWidget,
      );
      await tester.enterText(find.widgetWithText(TextField, 'Value'), '');
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a value.'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Value'),
        'https://example.com/c',
      );
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('https://example.com/c'), findsOneWidget);

      await _type(tester, 'Pages', '1.5');
      expect(find.text('Enter a whole number.'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Value'),
        '3000000000',
      );
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a whole number.'), findsOneWidget);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      await _type(tester, 'Amount', '1.555');
      expect(
        find.text('Enter an amount with at most two decimals.'),
        findsOneWidget,
      );
    });

    testWidgets('only changed fields are sent', (tester) async {
      final instance = _builtIn();
      await _openEditSheet(tester, 'Invoice', instance: instance);

      // Typed again as it was, the amount is no change.
      await _type(tester, 'Amount', '10');
      await _type(tester, 'Reference', 'R-9');
      await _save(tester);

      expect(instance.documentEditRequests.single, {
        'customFields': [
          {'field_name': 'Reference', 'value': 'R-9'},
        ],
      });
    });

    testWidgets('a field of the Library is added with its value', (
      tester,
    ) async {
      final instance = _builtIn();
      await _openEditSheet(tester, 'Receipt', instance: instance);

      await tester.tap(find.text('Add field'));
      await tester.pumpAndSettle();
      // Fields of other Libraries and Document links are not offered.
      expect(find.text('Sender'), findsNothing);
      expect(find.text('Related'), findsNothing);
      await tester.tap(find.text('Reference'));
      await tester.pump();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Value'), 'R-5');
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(find.text('R-5'), findsOneWidget);
      await _save(tester);
      expect(instance.documentEditRequests.single, {
        'customFields': [
          {'field_name': 'Reference', 'value': 'R-5'},
        ],
      });
      expect(instance.documents[1].customFields, {1: 'R-5'});
    });

    testWidgets('clearing, removing and Document links are not offered', (
      tester,
    ) async {
      await _openEditSheet(tester, 'Invoice', instance: _builtIn());

      expect(find.byTooltip('Field actions'), findsNothing);
      expect(_row(tester, 'Related').onTap, isNull);
      expect(_row(tester, 'Reference').onTap, isNotNull);
    });

    testWidgets('a value the Instance drops is named after saving', (
      tester,
    ) async {
      final instance = _builtIn()..dropCustomFieldIds = {1};
      await _openEditSheet(tester, 'Invoice', instance: instance);

      await _type(tester, 'Reference', 'R-2');
      await _save(tester);

      expect(
        find.text(
          'Saved, but not everything was taken: Value "R-2" is not valid '
          'for custom field "Reference" (string)',
        ),
        findsOneWidget,
      );
    });

    testWidgets('the group is disabled while another Library is picked', (
      tester,
    ) async {
      final instance = _builtIn()
        ..libraries = const [
          FakeLibrary(id: 1, name: 'Household', role: 'editor'),
          FakeLibrary(id: 2, name: 'Office', role: 'editor'),
        ];
      await _openEditSheet(tester, 'Invoice', instance: instance);
      expect(_row(tester, 'Reference').enabled, isTrue);

      await tester.tap(find.text('Library'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Office').last);
      await tester.pumpAndSettle();

      expect(_row(tester, 'Reference').enabled, isFalse);
      await _save(tester);
      expect(instance.documentEditRequests.single, {'libraryId': 2});
    });

    testWidgets('without permission to change the Document they stay '
        'read-only', (tester) async {
      tester.view.physicalSize = Size(
        tester.view.physicalSize.width,
        tester.view.physicalSize.height * 4,
      );
      addTearDown(tester.view.resetPhysicalSize);
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: _builtIn(),
        store: FakeCredentialStore(_aiCredentials),
      );
      await tester.tap(find.text('Documents'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Family letter'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();
      expect(find.text('Edit details'), findsNothing);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Details'));
      await tester.pumpAndSettle();
      expect(find.text('Sender'), findsOneWidget);
      expect(find.text('Grandma'), findsOneWidget);
    });
  });

  group('Paperless-ngx', () {
    testWidgets('an edit sends the complete list', (tester) async {
      final ngx = _ngx();
      await _openEditSheet(tester, 'Invoice', ngx: ngx);

      await _choose(tester, 'Paid', 'Yes');
      await _save(tester);

      final patch = ngx.requests.lastWhere((r) => r.method == 'PATCH').data;
      expect(patch, {
        'custom_fields': [
          {'field': 1, 'value': 'R-1'},
          {'field': 7, 'value': true},
        ],
      });
    });

    testWidgets('an added amount takes the default currency', (tester) async {
      final ngx = _ngx();
      await _openEditSheet(tester, 'Invoice', ngx: ngx);

      await tester.tap(find.text('Add field'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Amount'));
      await tester.pump();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('In EUR'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Value'), '-7');
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await _save(tester);

      final patch = ngx.requests.lastWhere((r) => r.method == 'PATCH').data;
      expect(patch, {
        'custom_fields': [
          {'field': 1, 'value': 'R-1'},
          {'field': 7, 'value': false},
          {'field': 5, 'value': 'EUR-7.00'},
        ],
      });
    });

    testWidgets('a value is cleared and a field removed', (tester) async {
      final ngx = _ngx();
      await _openEditSheet(tester, 'Invoice', ngx: ngx);

      await tester.tap(find.byTooltip('Field actions').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear value'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Field actions').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove field'));
      await tester.pumpAndSettle();

      expect(find.text('Paid'), findsNothing);
      await _save(tester);

      final patch = ngx.requests.lastWhere((r) => r.method == 'PATCH').data;
      expect(patch, {
        'custom_fields': [
          {'field': 1, 'value': null},
        ],
      });
      expect(ngx.documents.single.customFields, [
        {'field': 1, 'value': null},
      ]);
    });

    testWidgets('without Custom Field changes the body has none', (
      tester,
    ) async {
      final ngx = _ngx();
      await _openEditSheet(tester, 'Invoice', ngx: ngx);

      await tester.enterText(find.widgetWithText(TextField, 'Title'), 'Bill');
      await _save(tester);

      final patch = ngx.requests.lastWhere((r) => r.method == 'PATCH').data;
      expect(patch, {'title': 'Bill'});
    });

    testWidgets('a refused value keeps the sheet open naming the field', (
      tester,
    ) async {
      final ngx = _ngx()..rejectCustomFieldIds = {1};
      await _openEditSheet(tester, 'Invoice', ngx: ngx);

      await _type(tester, 'Reference', 'R-2');
      await _save(tester);

      expect(
        find.text(
          'The Instance did not accept the value of “Reference”. '
          'Nothing was saved.',
        ),
        findsOneWidget,
      );
      expect(find.text('Edit details'), findsOneWidget);
      expect(ngx.documents.single.customFields.first['value'], 'R-1');
    });
  });
}
