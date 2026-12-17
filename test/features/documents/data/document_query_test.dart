import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/documents/data/document_query.dart';

void main() {
  group('isNarrowed', () {
    test('a sort alone narrows nothing', () {
      expect(const DocumentQuery().isNarrowed, isFalse);
      expect(
        const DocumentQuery(
          sort: DocumentSort(DocumentSortField.title, descending: false),
        ).isNarrowed,
        isFalse,
      );
    });

    test('blank search text is no search', () {
      expect(const DocumentQuery(text: '   ').isNarrowed, isFalse);
      expect(const DocumentQuery(text: ' tax ').isNarrowed, isTrue);
    });

    test('a filter or a Library narrows the list', () {
      expect(const DocumentQuery(tags: TagFilter([1])).isNarrowed, isTrue);
      expect(const DocumentQuery(correspondentIds: [2]).isNarrowed, isTrue);
      expect(
        DocumentQuery(created: DayRange(from: DateTime(2026))).isNarrowed,
        isTrue,
      );
      expect(const DocumentQuery(libraryId: 3).isNarrowed, isTrue);
    });
  });
}
