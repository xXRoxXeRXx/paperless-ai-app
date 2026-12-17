import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/documents/data/document_query.dart';
import 'package:paperless_ai/features/documents/data/paperless_ai/paperless_ai_documents_json.dart';
import 'package:paperless_ai/features/documents/data/paperless_ai/paperless_ai_saved_views_json.dart';
import 'package:paperless_ai/features/documents/data/paperless_ngx/paperless_ngx_documents_json.dart';
import 'package:paperless_ai/features/documents/data/paperless_ngx/paperless_ngx_saved_views_json.dart';
import 'package:paperless_ai/features/documents/data/saved_view.dart';

Map<String, Object?> _rule(int type, Object? value) => {
  'rule_type': type,
  'value': value,
};

/// Every filter of the app, with a sort other than the default.
final _query = DocumentQuery(
  sort: const DocumentSort(DocumentSortField.title, descending: false),
  text: ' bill ',
  tags: const TagFilter([1, 2]),
  correspondentIds: const [4, 5],
  documentTypeIds: const [6],
  storagePathIds: const [7, 8],
  created: DayRange(from: DateTime(2026), to: DateTime(2026, 12, 31)),
  added: DayRange(from: DateTime(2026, 2), to: DateTime(2026, 3, 1)),
);

void main() {
  group('Paperless-AI', () {
    test('keeps the filter as it is stored, sort included', () {
      final view = parsePaperlessAiSavedView({
        'id': 7,
        'name': ' Open invoices ',
        'libraryId': 3,
        'filter': {
          'tagsNone': '4,5',
          'cf': '[{"field":2,"op":"exists"}]',
          'modifiedFrom': '2026-11-01',
          'sort': '-modified',
          'library': 3,
          'q': null,
        },
        'columns': <String>[],
        'inNavigation': true,
        'shared': true,
        'own': false,
      })!;

      expect(view.id, 7);
      expect(view.name, 'Open invoices');
      expect(view.pinned, isTrue);
      expect(view.shared, isTrue);
      expect(view.query?.parameters, {
        'tagsNone': '4,5',
        'cf': '[{"field":2,"op":"exists"}]',
        'modifiedFrom': '2026-11-01',
        'sort': '-modified',
        'library': '3',
      });
    });

    test('leaves out paging the client adds itself', () {
      final view = parsePaperlessAiSavedView({
        'id': 1,
        'name': 'A',
        'filter': {'q': 'tax', 'cursor': 'fc25', 'limit': '5'},
      })!;

      expect(view.query?.parameters, {'q': 'tax'});
    });

    test('a filter value that is no text cannot be opened', () {
      final view = parsePaperlessAiSavedView({
        'id': 1,
        'name': 'A',
        'filter': {
          'tags': [1, 2],
        },
      })!;

      expect(view.canOpen, isFalse);
    });

    test('skips entries without id or name', () {
      expect(parsePaperlessAiSavedView({'name': 'A'}), isNull);
      expect(parsePaperlessAiSavedView({'id': 1, 'name': ' '}), isNull);
      expect(parsePaperlessAiSavedView('view'), isNull);
    });
  });

  group('Paperless-ngx rules', () {
    test('each mapped rule type becomes its parameter', () {
      final cases = <int, (Object, String, String)>{
        0: ('bill', 'title__icontains', 'bill'),
        1: ('rent', 'content__icontains', 'rent'),
        2: ('12', 'archive_serial_number', '12'),
        3: ('4', 'correspondent__id', '4'),
        4: ('5', 'document_type__id', '5'),
        5: ('true', 'is_in_inbox', 'true'),
        6: ('1', 'tags__id__all', '1'),
        8: ('2026-01-01', 'created__lt', '2026-01-01'),
        9: ('2025-12-31', 'created__gt', '2025-12-31'),
        10: ('2026', 'created__year', '2026'),
        11: ('3', 'created__month', '3'),
        12: ('9', 'created__day', '9'),
        13: ('2026-02-01', 'added__date__lt', '2026-02-01'),
        14: ('2026-01-31', 'added__date__gt', '2026-01-31'),
        15: ('2026-03-01', 'modified__date__lt', '2026-03-01'),
        16: ('2026-02-28', 'modified__date__gt', '2026-02-28'),
        17: ('8', 'tags__id__none', '8'),
        19: ('lease', 'title_content', 'lease'),
        20: ('tax AND 2026', 'query', 'tax AND 2026'),
        21: (42, 'more_like_id', '42'),
        22: ('2', 'tags__id__in', '2'),
        23: ('10', 'archive_serial_number__gt', '10'),
        24: ('20', 'archive_serial_number__lt', '20'),
        25: ('6', 'storage_path__id', '6'),
        26: ('4', 'correspondent__id__in', '4'),
        27: ('4', 'correspondent__id__none', '4'),
        28: ('5', 'document_type__id__in', '5'),
        29: ('5', 'document_type__id__none', '5'),
        30: ('6', 'storage_path__id__in', '6'),
        31: ('6', 'storage_path__id__none', '6'),
        42: ('["OR",[[1,"exists",true]]]', 'custom_field_query', ''),
        43: ('2026-06-30', 'created__lte', '2026-06-30'),
        44: ('2026-01-01', 'created__gte', '2026-01-01'),
        45: ('2026-06-30', 'added__date__lte', '2026-06-30'),
        46: ('2026-01-01', 'added__date__gte', '2026-01-01'),
        48: ('invoice', 'title_search', 'invoice'),
        49: ('invoice', 'text', 'invoice'),
      };
      for (final MapEntry(key: type, value: (value, name, expected))
          in cases.entries) {
        final parameters = paperlessNgxSavedViewParameters([
          _rule(type, value),
        ]);
        expect(parameters, {
          name: expected.isEmpty ? value : expected,
        }, reason: 'rule type $type');
      }
    });

    test('rules with one id each are joined', () {
      expect(
        paperlessNgxSavedViewParameters([
          _rule(6, '1'),
          _rule(6, '2'),
          _rule(17, '3'),
          _rule(26, '4'),
          _rule(26, '5'),
        ]),
        {
          'tags__id__all': '1,2',
          'tags__id__none': '3',
          'correspondent__id__in': '4,5',
        },
      );
    });

    test('sort field and direction become ordering', () {
      expect(
        paperlessNgxSavedViewParameters(
          const [],
          sortField: 'title',
          sortReverse: false,
        ),
        {'ordering': 'title'},
      );
      expect(
        paperlessNgxSavedViewParameters(
          const [],
          sortField: 'archive_serial_number',
          sortReverse: true,
        ),
        {'ordering': '-archive_serial_number'},
      );
      expect(paperlessNgxSavedViewParameters(const []), isEmpty);
    });

    test('a rule the app does not translate makes the view unopenable', () {
      for (final type in [7, 18, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 47]) {
        expect(
          paperlessNgxSavedViewParameters([_rule(6, '1'), _rule(type, '1')]),
          isNull,
          reason: 'rule type $type',
        );
      }
      expect(paperlessNgxSavedViewParameters([_rule(99, 'x')]), isNull);
    });

    test('a rule without a usable value makes the view unopenable', () {
      expect(paperlessNgxSavedViewParameters([_rule(26, null)]), isNull);
      expect(paperlessNgxSavedViewParameters([_rule(0, '  ')]), isNull);
      expect(paperlessNgxSavedViewParameters([_rule(6, 'abc')]), isNull);
      expect(paperlessNgxSavedViewParameters([_rule(0, true)]), isNull);
    });

    test('a one-value rule given twice makes the view unopenable', () {
      expect(
        paperlessNgxSavedViewParameters([_rule(0, 'a'), _rule(0, 'b')]),
        isNull,
      );
    });

    test('rules that are no list make the view unopenable', () {
      expect(paperlessNgxSavedViewParameters(null), isNull);
      expect(paperlessNgxSavedViewParameters({'rule_type': 0}), isNull);
    });
  });

  group('Paperless-ngx views', () {
    Map<String, Object?> view(int id, {Object? sidebar}) => {
      'id': id,
      'name': 'View $id',
      'show_in_sidebar': ?sidebar,
      'sort_field': 'created',
      'sort_reverse': true,
      'filter_rules': [_rule(6, '1')],
    };

    test('API v9: the view says whether it is in the sidebar', () {
      final views = [view(1, sidebar: true), view(2, sidebar: false)];

      expect(paperlessNgxSavedViewsCarrySidebar(views), isTrue);
      final pinned = parsePaperlessNgxSavedView(views.first)!;
      expect(pinned.pinned, isTrue);
      expect(pinned.query?.parameters, {
        'ordering': '-created',
        'tags__id__all': '1',
      });
      expect(parsePaperlessNgxSavedView(views.last)!.pinned, isFalse);
    });

    test('API v10: the UI settings name the views in the sidebar', () {
      final views = [view(1), view(2)];
      final sidebar = parsePaperlessNgxSidebarViewIds({
        'settings': {
          'saved_views': {
            'sidebar_views_visible_ids': [2, '9', 'x'],
          },
        },
      });

      expect(paperlessNgxSavedViewsCarrySidebar(views), isFalse);
      expect(sidebar, {2, 9});
      expect(
        [
          for (final v in views)
            parsePaperlessNgxSavedView(v, sidebarViewIds: sidebar)!.pinned,
        ],
        [false, true],
      );
      expect(parsePaperlessNgxSidebarViewIds({'settings': {}}), isEmpty);
    });
  });

  test('pinned views come first, then each by name', () {
    const views = [
      SavedView(id: 1, name: 'beta', query: SavedViewQuery({})),
      SavedView(id: 2, name: 'Zeta', query: SavedViewQuery({}), pinned: true),
      SavedView(id: 3, name: 'Alpha', query: SavedViewQuery({})),
      SavedView(id: 4, name: 'Inbox', query: SavedViewQuery({}), pinned: true),
    ];

    expect(
      [for (final v in sortSavedViews(views)) v.name],
      ['Inbox', 'Zeta', 'Alpha', 'beta'],
    );
  });

  group('saving a view', () {
    test('Paperless-AI stores the list parameters as the filter', () {
      final json = paperlessAiSavedViewJson(
        SavedViewDraft(
          name: ' Bills ',
          query: _query.copyWith(libraryId: 3),
          pinned: true,
          libraryId: 1,
        ),
      );

      expect(json, {
        'name': 'Bills',
        'filter': paperlessAiDocumentQueryParameters(
          _query.copyWith(libraryId: 3),
        ),
        'inNavigation': true,
        'libraryId': 1,
      });
      expect((json['filter']! as Map)['sort'], 'title');
    });

    test('Paperless-AI tells which views are the user\'s own', () {
      SavedView parse(Object? own) => parsePaperlessAiSavedView({
        'id': 1,
        'name': 'Bills',
        'filter': const {},
        'own': own,
      })!;

      expect(parse(true).canChange, isTrue);
      expect(parse(false).canChange, isFalse);
      expect(parse(null).canChange, isFalse);
    });

    test('Paperless-ngx writes one rule per id, and the sort', () {
      final json = paperlessNgxSavedViewJson(
        SavedViewDraft(name: ' Bills ', query: _query, pinned: true),
      );

      expect(json, {
        'name': 'Bills',
        'show_on_dashboard': false,
        'show_in_sidebar': false,
        'sort_field': 'title',
        'sort_reverse': false,
        'filter_rules': [
          _rule(20, 'bill'),
          _rule(6, '1'),
          _rule(6, '2'),
          _rule(26, '4'),
          _rule(26, '5'),
          _rule(28, '6'),
          _rule(30, '7'),
          _rule(30, '8'),
          _rule(44, '2026-01-01'),
          _rule(43, '2026-12-31'),
          _rule(46, '2026-02-01'),
          _rule(45, '2026-03-01'),
        ],
      });
    });

    test('a Paperless-ngx view opens with the parameters of the list it '
        'was saved from', () {
      for (final query in [
        _query,
        const DocumentQuery(),
        const DocumentQuery(text: 'tax', tags: TagFilter([3])),
      ]) {
        final json = paperlessNgxSavedViewJson(
          SavedViewDraft(name: 'View', query: query),
        );

        expect(
          paperlessNgxSavedViewParameters(
            json['filter_rules'],
            sortField: json['sort_field'] as String?,
            sortReverse: json['sort_reverse'] == true,
          ),
          paperlessNgxDocumentQueryParameters(query),
        );
      }
    });

    test('Paperless-ngx says which views the user may change', () {
      SavedView parse(Object? canChange) => parsePaperlessNgxSavedView({
        'id': 1,
        'name': 'Bills',
        'filter_rules': const <Object?>[],
        'user_can_change': ?canChange,
      })!;

      expect(parse(true).canChange, isTrue);
      expect(parse(false).canChange, isFalse);
      expect(parse(null).canChange, isTrue);
    });
  });
}
