import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/documents/data/paperless_ai/paperless_ai_documents_json.dart';

void main() {
  group('parsePaperlessAiDocumentMetadata customFields', () {
    test('reads the Custom Field definitions with type, currency, options '
        'and Library', () {
      final metadata = parsePaperlessAiDocumentMetadata({
        'customFields': [
          {
            'id': 4,
            'name': 'Amount',
            'data_type': 'monetary',
            'extra_data': {'default_currency': 'EUR', 'select_options': []},
            'library_id': 2,
          },
          {
            'id': 5,
            'name': 'Priority',
            'data_type': 'select',
            'extra_data': {
              'default_currency': null,
              'select_options': [
                {'id': 'a1', 'label': 'High'},
                {'id': 'b2', 'label': 'Low'},
              ],
            },
          },
        ],
      });

      expect(metadata.customFields, hasLength(2));
      final amount = metadata.customFields.first;
      expect(amount.id, 4);
      expect(amount.name, 'Amount');
      expect(amount.dataType, 'monetary');
      expect(amount.defaultCurrency, 'EUR');
      expect(amount.libraryId, 2);
      final priority = metadata.customFields.last;
      expect(priority.libraryId, isNull);
      expect(priority.defaultCurrency, isNull);
      expect(
        [for (final o in priority.selectOptions) '${o.id}=${o.label}'],
        ['a1=High', 'b2=Low'],
      );
    });

    test('numbers plain-string select options of Paperless-ngx by their '
        'position', () {
      final metadata = parsePaperlessAiDocumentMetadata({
        'customFields': [
          {
            'id': 6,
            'name': 'Colour',
            'data_type': 'select',
            'extra_data': {
              'select_options': ['Red', 'Green'],
            },
          },
        ],
      });

      expect(
        [
          for (final o in metadata.customFields.single.selectOptions)
            '${o.id}=${o.label}',
        ],
        ['0=Red', '1=Green'],
      );
    });

    test('skips definitions without id, name or type and tolerates a '
        'missing extra_data', () {
      final metadata = parsePaperlessAiDocumentMetadata({
        'customFields': [
          {'id': 1, 'name': 'No type'},
          {'name': 'No id', 'data_type': 'string'},
          {'id': 2, 'name': 'Note', 'data_type': 'string', 'extra_data': null},
          'garbage',
        ],
      });

      expect(metadata.customFields.single.id, 2);
      expect(metadata.customFields.single.selectOptions, isEmpty);
    });

    test('finds a definition by id within the Document\'s Library', () {
      final metadata = parsePaperlessAiDocumentMetadata({
        'customFields': [
          {
            'id': 1,
            'name': 'Elsewhere',
            'data_type': 'string',
            'library_id': 3,
          },
          {'id': 1, 'name': 'Here', 'data_type': 'string', 'library_id': 2},
        ],
      });

      expect(metadata.customField(1, libraryId: 2)?.name, 'Here');
      expect(metadata.customField(1, libraryId: 3)?.name, 'Elsewhere');
      expect(metadata.customField(9), isNull);
      expect(metadata.inLibrary(2).customFields.single.name, 'Here');
    });
  });

  group('parsePaperlessAiDocumentDetail custom_fields', () {
    test('reads each field id with its raw value, in order', () {
      final detail = parsePaperlessAiDocumentDetail({
        'id': 42,
        'title': 'Invoice',
        'custom_fields': [
          {'field': 4, 'value': 'EUR12.50'},
          {'field': 7, 'value': null},
          {
            'field': 8,
            'value': [3, 9],
          },
          {'value': 'no field id'},
          'garbage',
        ],
      })!;

      expect([for (final f in detail.customFields) f.fieldId], [4, 7, 8]);
      expect(detail.customFields[0].value, 'EUR12.50');
      expect(detail.customFields[1].value, isNull);
      expect(detail.customFields[2].value, [3, 9]);
    });

    test('has no Custom Fields when the payload carries none', () {
      final detail = parsePaperlessAiDocumentDetail({
        'id': 42,
        'title': 'Invoice',
      })!;

      expect(detail.customFields, isEmpty);
    });
  });
}
