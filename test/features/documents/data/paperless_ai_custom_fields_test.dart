import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/documents/data/document_metadata.dart';
import 'package:paperless_ai/features/documents/data/document_update.dart';
import 'package:paperless_ai/features/documents/data/documents_repository.dart';
import 'package:paperless_ai/features/documents/data/paperless_ai/paperless_ai_documents_repository.dart';

import '../../../support/fake_app_cache.dart';
import '../../../support/fake_instance.dart';

const _fields = [
  FakeCustomField(1, 'Reference', 'string'),
  FakeCustomField(2, 'Remarks', 'longtext'),
  FakeCustomField(3, 'Pages', 'integer'),
  FakeCustomField(4, 'Rate', 'float'),
  FakeCustomField(5, 'Amount', 'monetary', defaultCurrency: 'EUR'),
  FakeCustomField(6, 'Due', 'date'),
  FakeCustomField(7, 'Paid', 'boolean'),
  FakeCustomField(8, 'Portal', 'url'),
  FakeCustomField(
    9,
    'Status',
    'select',
    selectOptions: [
      {'id': 'a1', 'label': 'Open'},
      {'id': 'b2', 'label': 'Done'},
    ],
  ),
];

CustomFieldDefinition _definition(int id) {
  final f = _fields.firstWhere((f) => f.id == id);
  return CustomFieldDefinition(
    id: f.id,
    name: f.name,
    dataType: f.dataType,
    defaultCurrency: f.defaultCurrency,
    selectOptions: [
      for (final o in f.selectOptions.cast<Map<String, Object?>>())
        CustomFieldSelectOption(
          id: o['id']! as String,
          label: o['label']! as String,
        ),
    ],
  );
}

void main() {
  late FakeInstance instance;

  DocumentsRepository repository() => PaperlessAiDocumentsRepository(
    client: InstanceClient(
      url: InstanceUrl.parse(FakeInstance.baseUrl),
      apiKey: FakeInstance.validKey,
      httpAdapter: instance,
    ),
    cache: FakeAppCache(),
  );

  setUp(() {
    instance = FakeInstance()
      ..customFields = _fields
      ..documents = const [
        FakeDocument(1, title: 'Invoice', customFields: {1: 'R-1', 7: false}),
      ];
  });

  test('each type goes by name as the text the Instance converts', () async {
    final saved = await repository().updateDocument(
      1,
      DocumentUpdate(
        customFields: [
          CustomFieldEdit.set(_definition(1), 'R-2'),
          CustomFieldEdit.set(_definition(2), 'Line one\nLine two'),
          CustomFieldEdit.set(_definition(3), 12),
          CustomFieldEdit.set(_definition(4), 2.5),
          CustomFieldEdit.set(_definition(5), 'EUR12.50'),
          CustomFieldEdit.set(_definition(6), '2027-01-31'),
          CustomFieldEdit.set(_definition(7), true),
          CustomFieldEdit.set(_definition(8), 'https://example.com/a'),
          CustomFieldEdit.set(_definition(9), 'b2'),
        ],
      ),
    );

    expect(instance.documentEditRequests.single, {
      'customFields': [
        {'field_name': 'Reference', 'value': 'R-2'},
        {'field_name': 'Remarks', 'value': 'Line one\nLine two'},
        {'field_name': 'Pages', 'value': '12'},
        {'field_name': 'Rate', 'value': '2.5'},
        {'field_name': 'Amount', 'value': 'EUR12.50'},
        {'field_name': 'Due', 'value': '2027-01-31'},
        {'field_name': 'Paid', 'value': 'true'},
        {'field_name': 'Portal', 'value': 'https://example.com/a'},
        {'field_name': 'Status', 'value': 'Done'},
      ],
    });
    expect(saved.notes, isEmpty);
    expect(
      {for (final v in saved.document.customFields) v.fieldId: v.value},
      {
        1: 'R-2',
        7: true,
        2: 'Line one\nLine two',
        3: 12,
        4: 2.5,
        5: 'EUR12.50',
        6: '2027-01-31',
        8: 'https://example.com/a',
        9: 'b2',
      },
    );
  });

  test('only the edited fields are sent; the others stay', () async {
    final saved = await repository().updateDocument(
      1,
      DocumentUpdate(customFields: [CustomFieldEdit.set(_definition(7), true)]),
    );

    expect(instance.documentEditRequests.single, {
      'customFields': [
        {'field_name': 'Paid', 'value': 'true'},
      ],
    });
    expect(
      {for (final v in saved.document.customFields) v.fieldId: v.value},
      {1: 'R-1', 7: true},
    );
  });

  test('a value the Instance drops comes back as a note', () async {
    final saved = await repository().updateDocument(
      1,
      DocumentUpdate(
        title: 'Invoice 7',
        customFields: [CustomFieldEdit.set(_definition(8), 'not a link')],
      ),
    );

    expect(saved.document.title, 'Invoice 7');
    expect(saved.notes, [
      'Value "not a link" is not valid for custom field "Portal" (url)',
    ]);
  });

  test('an update without Custom Field edits leaves them out', () async {
    await repository().updateDocument(
      1,
      const DocumentUpdate(title: 'New', customFields: []),
    );
    expect(instance.documentEditRequests.single, {'title': 'New'});
  });
}
