import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_client.dart';
import 'package:paperless_ai/features/documents/data/document_binary_cache.dart';
import 'package:paperless_ai/features/documents/data/document_query.dart';
import 'package:paperless_ai/features/documents/data/document_update.dart';
import 'package:paperless_ai/features/documents/data/documents_repository.dart';
import 'package:paperless_ai/features/documents/data/paperless_ngx/paperless_ngx_documents_repository.dart';

import '../../../../support/fake_app_cache.dart';
import '../../../../support/fake_ngx_instance.dart';

FakeNgxUser _userWith(Set<String> permissions) => FakeNgxUser(
  id: 3,
  username: FakeNgxInstance.validUsername,
  password: FakeNgxInstance.validPassword,
  token: FakeNgxInstance.validToken,
  permissions: permissions,
);

void main() {
  late FakeNgxInstance ngx;
  late FakeAppCache cache;

  DocumentsRepository repository() => PaperlessNgxDocumentsRepository(
    client: PaperlessNgxClient(
      url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
      token: FakeNgxInstance.validToken,
      httpAdapter: ngx,
    ),
    cache: cache,
  );

  Map<String, Object?> lastPatch() =>
      ngx.requests.lastWhere((r) => r.method == 'PATCH').data
          as Map<String, Object?>;

  setUp(() {
    cache = FakeAppCache();
    ngx = FakeNgxInstance()
      ..tags = const [
        FakeNgxItem(id: 1, name: 'Invoice'),
        FakeNgxItem(id: 2, name: 'Tax'),
      ]
      ..correspondents = const [FakeNgxItem(id: 5, name: 'ACME')]
      ..documentTypes = const [FakeNgxItem(id: 7, name: 'Bill')]
      ..documents = [
        FakeNgxDocument(
          id: 1,
          title: 'Power bill',
          tags: [1],
          correspondent: 5,
          documentType: 7,
        ),
        FakeNgxDocument(id: 2, title: 'Locked', userCanChange: false),
        FakeNgxDocument(id: 3, title: 'Kept', userCanDelete: false),
      ];
  });

  group('edit', () {
    test(
      'sends only the changed fields and reads the Document again',
      () async {
        final saved = (await repository().updateDocument(
          1,
          DocumentUpdate(title: 'Electricity', created: DateTime(2026, 4, 2)),
        )).document;

        expect(lastPatch(), {'title': 'Electricity', 'created': '2026-04-02'});
        expect(saved.title, 'Electricity');
        expect(saved.created, DateTime(2026, 4, 2));
        expect(saved.userCanChange, isTrue);
        final patch = ngx.requests.indexWhere((r) => r.method == 'PATCH');
        expect(
          ngx.requests.skip(patch + 1).map((r) => r.uri.path),
          contains('/api/documents/1/'),
        );
      },
    );

    test('turns names into ids; tags replace the Document\'s tags', () async {
      await repository().updateDocument(
        1,
        const DocumentUpdate(
          correspondent: MetadataChange('ACME'),
          documentType: MetadataChange('Bill'),
          tags: ['Tax', 'Invoice'],
        ),
      );

      expect(lastPatch(), {
        'correspondent': 5,
        'document_type': 7,
        'tags': [2, 1],
      });
      expect(ngx.documents.first.tags, [2, 1]);
    });

    test('clears correspondent, type and tags', () async {
      final saved = (await repository().updateDocument(
        1,
        const DocumentUpdate(
          correspondent: MetadataChange(null),
          documentType: MetadataChange(null),
          tags: [],
        ),
      )).document;

      expect(lastPatch(), {
        'correspondent': null,
        'document_type': null,
        'tags': <int>[],
      });
      expect(saved.correspondentId, isNull);
      expect(saved.tagIds, isEmpty);
      expect(
        ngx.requests.where((r) => r.uri.path == '/api/tags/'),
        isEmpty,
        reason: 'no names to look up',
      );
    });

    test('a name the Instance does not know is created first, with Auto '
        'matching', () async {
      final saved = (await repository().updateDocument(
        1,
        const DocumentUpdate(
          correspondent: MetadataChange('Utility Co'),
          tags: ['Invoice', 'Energy'],
        ),
      )).document;

      expect(ngx.created['/api/correspondents/'], [
        {'name': 'Utility Co', 'matching_algorithm': 6},
      ]);
      expect(ngx.created['/api/tags/'], [
        {'name': 'Energy', 'matching_algorithm': 6},
      ]);
      final energy = ngx.tags.singleWhere((t) => t.name == 'Energy');
      final utility = ngx.correspondents.singleWhere(
        (c) => c.name == 'Utility Co',
      );
      expect(lastPatch()['tags'], [1, energy.id]);
      expect(saved.correspondentId, utility.id);
    });

    test(
      'without the permission to add a tag, creating one is refused',
      () async {
        ngx.users[0] = _userWith(
          allNgxDocumentPermissions.difference({'add_tag'}),
        );

        await expectLater(
          repository().updateDocument(
            1,
            const DocumentUpdate(tags: ['Energy']),
          ),
          throwsA(isA<ForbiddenError>()),
        );
        expect(ngx.requests.where((r) => r.method == 'PATCH'), isEmpty);
      },
    );

    test('a Document the user may not change is refused with its own '
        'error', () async {
      await expectLater(
        repository().updateDocument(2, const DocumentUpdate(title: 'x')),
        throwsA(isA<NoDocumentPermissionError>()),
      );
      expect(ngx.documents[1].title, 'Locked');
    });

    test('rows and details carry user_can_change', () async {
      final repo = repository();
      final rows = (await repo.fetchPage(const DocumentQuery())).items
          .map((r) => (r.id, r.userCanChange));
      expect(rows, containsAll([(1, true), (2, false)]));
      expect((await repo.fetchDocument(2)).userCanChange, isFalse);
    });
  });

  group('delete', () {
    test(
      'moves the Document to the trash and drops its cached files',
      () async {
        cache.entries[DocumentBinaryCache.fileKey(1)] =
            FakeNgxInstance.fileBytes(1);
        cache.entries[DocumentBinaryCache.thumbnailKey(1)] =
            FakeNgxInstance.thumbnailBytes(1);

        await repository().deleteDocument(1);

        final request = ngx.requests.last;
        expect(request.method, 'DELETE');
        expect(request.uri.path, '/api/documents/1/');
        expect(ngx.trashed.single.id, 1);
        expect(cache.entries, isEmpty);
      },
    );

    test('a Document the user may not delete is refused with its own '
        'error', () async {
      await expectLater(
        repository().deleteDocument(3),
        throwsA(isA<NoDocumentPermissionError>()),
      );
      expect(ngx.trashed, isEmpty);
    });

    test('without the global delete permission it is refused too', () async {
      ngx.users[0] = _userWith(
        allNgxDocumentPermissions.difference({'delete_document'}),
      );
      await expectLater(
        repository().deleteDocument(1),
        throwsA(isA<NoDocumentPermissionError>()),
      );
    });
  });
}
