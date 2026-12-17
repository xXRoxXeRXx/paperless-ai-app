import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_client.dart';
import 'package:paperless_ai/features/documents/data/document_metadata.dart';
import 'package:paperless_ai/features/documents/data/document_update.dart';
import 'package:paperless_ai/features/documents/data/documents_repository.dart';
import 'package:paperless_ai/features/documents/data/paperless_ngx/paperless_ngx_documents_repository.dart';

import '../../../../support/fake_app_cache.dart';
import '../../../../support/fake_ngx_instance.dart';

const _types = {
  1: ('Reference', 'string'),
  2: ('Remarks', 'longtext'),
  3: ('Pages', 'integer'),
  4: ('Rate', 'float'),
  5: ('Amount', 'monetary'),
  6: ('Due', 'date'),
  7: ('Paid', 'boolean'),
  8: ('Portal', 'url'),
  9: ('Status', 'select'),
  10: ('Related', 'documentlink'),
};

const _options = [
  {'id': 'a1', 'label': 'Open'},
  {'id': 'b2', 'label': 'Done'},
];

CustomFieldDefinition _definition(int id) => CustomFieldDefinition(
  id: id,
  name: _types[id]!.$1,
  dataType: _types[id]!.$2,
);

void main() {
  late FakeNgxInstance ngx;

  DocumentsRepository repository() => PaperlessNgxDocumentsRepository(
    client: PaperlessNgxClient(
      url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
      token: FakeNgxInstance.validToken,
      httpAdapter: ngx,
    ),
    cache: FakeAppCache(),
  );

  Object? lastPatch() =>
      ngx.requests.lastWhere((r) => r.method == 'PATCH').data;

  setUp(() {
    ngx = FakeNgxInstance()
      ..customFields = [
        for (final MapEntry(:key, :value) in _types.entries)
          FakeNgxItem(
            id: key,
            name: value.$1,
            dataType: value.$2,
            extraData: value.$2 == 'select'
                ? const {'select_options': _options}
                : null,
          ),
      ]
      ..documents = [
        FakeNgxDocument(
          id: 1,
          title: 'Invoice',
          customFields: [
            {'field': 1, 'value': 'R-1'},
            {
              'field': 10,
              'value': [2],
            },
            {'field': 7, 'value': false},
          ],
        ),
      ];
  });

  test('each type goes as its typed value, with the unchanged ones', () async {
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

    expect(lastPatch(), {
      'custom_fields': [
        {'field': 1, 'value': 'R-2'},
        {
          'field': 10,
          'value': [2],
        },
        {'field': 7, 'value': true},
        {'field': 2, 'value': 'Line one\nLine two'},
        {'field': 3, 'value': 12},
        {'field': 4, 'value': 2.5},
        {'field': 5, 'value': 'EUR12.50'},
        {'field': 6, 'value': '2027-01-31'},
        {'field': 8, 'value': 'https://example.com/a'},
        {'field': 9, 'value': 'b2'},
      ],
    });
    expect(saved.notes, isEmpty);
    expect(saved.document.customFields, hasLength(10));
  });

  test('a cleared value is null and stays on the Document', () async {
    await repository().updateDocument(
      1,
      DocumentUpdate(customFields: [CustomFieldEdit.clear(_definition(1))]),
    );
    expect(lastPatch(), {
      'custom_fields': [
        {'field': 1, 'value': null},
        {
          'field': 10,
          'value': [2],
        },
        {'field': 7, 'value': false},
      ],
    });
    expect(ngx.documents.single.customFields.first, {
      'field': 1,
      'value': null,
    });
  });

  test('a removed field is left out of the list', () async {
    await repository().updateDocument(
      1,
      DocumentUpdate(customFields: [CustomFieldEdit.remove(_definition(10))]),
    );
    expect(lastPatch(), {
      'custom_fields': [
        {'field': 1, 'value': 'R-1'},
        {'field': 7, 'value': false},
      ],
    });
    expect(ngx.documents.single.customFields, hasLength(2));
  });

  test('a field added and cleared again stays without a value', () async {
    await repository().updateDocument(
      1,
      DocumentUpdate(customFields: [CustomFieldEdit.clear(_definition(3))]),
    );
    expect((lastPatch()! as Map)['custom_fields'], [
      {'field': 1, 'value': 'R-1'},
      {
        'field': 10,
        'value': [2],
      },
      {'field': 7, 'value': false},
      {'field': 3, 'value': null},
    ]);
  });

  test('the list is read again, keeping fields added meanwhile', () async {
    ngx.documents.single.customFields = [
      ...ngx.documents.single.customFields,
      {'field': 3, 'value': 4},
    ];
    await repository().updateDocument(
      1,
      DocumentUpdate(customFields: [CustomFieldEdit.set(_definition(7), true)]),
    );
    expect(
      (lastPatch()! as Map)['custom_fields'],
      contains(equals({'field': 3, 'value': 4})),
    );
  });

  test('without Custom Field edits the body has no custom_fields', () async {
    await repository().updateDocument(
      1,
      const DocumentUpdate(title: 'New', customFields: []),
    );
    expect(lastPatch(), {'title': 'New'});
  });

  test('a refused value fails the whole change naming the field', () async {
    ngx.rejectCustomFieldIds = {7};
    await expectLater(
      repository().updateDocument(
        1,
        DocumentUpdate(
          title: 'New',
          customFields: [CustomFieldEdit.set(_definition(7), true)],
        ),
      ),
      throwsA(
        isA<CustomFieldRejectedError>().having((e) => e.fieldId, 'fieldId', 7),
      ),
    );
    expect(ngx.documents.single.title, 'Invoice');
  });
}
