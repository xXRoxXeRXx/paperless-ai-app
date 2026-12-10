import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/widgets/app_list_item.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
  apiKey: FakeNgxInstance.validToken,
  instanceType: InstanceType.paperlessNgx,
);

const _longText = 'First line\nSecond line with **no** markdown';

FakeNgxInstance _instance(List<Map<String, Object?>> values) =>
    FakeNgxInstance()
      ..customFields = const [
        FakeNgxItem(id: 1, name: 'Customer number', dataType: 'string'),
        FakeNgxItem(id: 2, name: 'Remarks', dataType: 'longtext'),
        FakeNgxItem(id: 3, name: 'Portal', dataType: 'url'),
        FakeNgxItem(id: 4, name: 'Due', dataType: 'date'),
        FakeNgxItem(id: 5, name: 'Paid', dataType: 'boolean'),
        FakeNgxItem(id: 6, name: 'Pages', dataType: 'integer'),
        FakeNgxItem(id: 7, name: 'Rate', dataType: 'float'),
        FakeNgxItem(
          id: 8,
          name: 'Amount',
          dataType: 'monetary',
          extraData: {'default_currency': 'USD'},
        ),
        FakeNgxItem(id: 9, name: 'Legacy amount', dataType: 'monetary'),
        FakeNgxItem(
          id: 10,
          name: 'Priority',
          dataType: 'select',
          extraData: {
            'select_options': [
              {'id': 'aB3x', 'label': 'High'},
              {'id': 'kQ9z', 'label': 'Low'},
            ],
          },
        ),
        FakeNgxItem(
          id: 11,
          name: 'Old priority',
          dataType: 'select',
          extraData: {
            'select_options': ['Urgent', 'Later'],
          },
        ),
        FakeNgxItem(id: 12, name: 'Related', dataType: 'documentlink'),
      ]
      ..documents = [
        FakeNgxDocument(id: 42, title: 'Contract', customFields: values),
      ];

Future<void> _openDetails(WidgetTester tester, FakeNgxInstance ngx) async {
  tester.view.physicalSize = Size(
    tester.view.physicalSize.width,
    tester.view.physicalSize.height * 5,
  );
  addTearDown(tester.view.resetPhysicalSize);
  await pumpTestApp(
    tester,
    locale: const Locale('en'),
    httpAdapter: ngx,
    store: FakeCredentialStore(_credentials),
  );
  await tester.tap(find.text('Documents'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Contract'));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Details'));
  await tester.pumpAndSettle();
}

void _expectRow(String label, String value) => expect(
  find.descendant(
    of: find.ancestor(of: find.text(label), matching: find.byType(AppListItem)),
    matching: find.text(value),
  ),
  findsOneWidget,
  reason: '$label row shows $value',
);

void main() {
  testWidgets('every data type shows formatted by its type', (tester) async {
    await _openDetails(
      tester,
      _instance([
        {'field': 1, 'value': 'C-1017'},
        {'field': 2, 'value': _longText},
        {'field': 3, 'value': 'https://portal.example.com/c/1017'},
        {'field': 4, 'value': '2026-11-30'},
        {'field': 5, 'value': true},
        {'field': 6, 'value': 1200},
        {'field': 7, 'value': 3.5},
        {'field': 8, 'value': 'EUR1234.50'},
        {'field': 9, 'value': 99.5},
        {'field': 10, 'value': 'kQ9z'},
        {'field': 11, 'value': 0},
        {
          'field': 12,
          'value': [7, 8],
        },
      ]),
    );

    _expectRow('Customer number', 'C-1017');
    _expectRow('Remarks', _longText);
    _expectRow('Portal', 'https://portal.example.com/c/1017');
    expect(find.byTooltip('Open link'), findsOneWidget);
    _expectRow('Due', 'Nov 30, 2026');
    _expectRow('Paid', 'Yes');
    _expectRow('Pages', '1,200');
    _expectRow('Rate', '3.5');
    _expectRow('Amount', '€1,234.50');
    _expectRow('Legacy amount', '99.50');
    _expectRow('Priority', 'Low');
    _expectRow('Old priority', 'Urgent');
    _expectRow('Related', '#7, #8');
  });

  testWidgets('a monetary value without a currency uses the default one', (
    tester,
  ) async {
    await _openDetails(
      tester,
      _instance([
        {'field': 8, 'value': '12.00'},
        {'field': 5, 'value': false},
        {'field': 1, 'value': null},
      ]),
    );

    _expectRow('Amount', r'$12.00');
    _expectRow('Paid', 'No');
    _expectRow('Customer number', '–');
  });
}
