import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/documents/data/share_links_repository.dart';
import 'package:paperless_ai/features/documents/data/document_notes_repository.dart';
import 'package:paperless_ai/features/documents/data/paperless_ai/paperless_ai_share_links_repository.dart';
import 'package:paperless_ai/features/documents/data/paperless_ai/paperless_ai_document_notes_repository.dart';
import 'package:paperless_ai/features/documents/data/paperless_ai/paperless_ai_documents_repository.dart';
import 'package:paperless_ai/features/documents/data/paperless_ai/paperless_ai_documents_json.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/documents/data/document_query.dart';
import 'package:paperless_ai/features/documents/data/document_update.dart';
import 'package:paperless_ai/features/documents/data/documents_repository.dart';
import 'package:paperless_ai/features/documents/data/share_link.dart';

import '../../../support/fake_app_cache.dart';
import '../../../support/fake_instance.dart';

void main() {
  late FakeInstance instance;
  late FakeAppCache cache;

  InstanceClient client() => InstanceClient(
    url: InstanceUrl.parse(FakeInstance.baseUrl),
    apiKey: FakeInstance.validKey,
    httpAdapter: instance,
  );

  DocumentsRepository repository() =>
      PaperlessAiDocumentsRepository(client: client(), cache: cache);

  DocumentNotesRepository notesRepository() =>
      PaperlessAiDocumentNotesRepository(client());

  ShareLinksRepository shareLinks() =>
      PaperlessAiShareLinksRepository(client());

  setUp(() {
    instance = FakeInstance();
    cache = FakeAppCache();
  });

  group('document query', () {
    test('lists the newest created Documents first by default', () {
      expect(paperlessAiDocumentQueryParameters(const DocumentQuery()), {
        'sort': '-created',
      });
    });

    test('sends every sort in both directions', () {
      String sortOf(DocumentSortField field, {required bool descending}) =>
          paperlessAiDocumentQueryParameters(
            DocumentQuery(sort: DocumentSort(field, descending: descending)),
          )['sort']!;

      expect(sortOf(DocumentSortField.created, descending: false), 'created');
      expect(sortOf(DocumentSortField.added, descending: true), '-added');
      expect(sortOf(DocumentSortField.added, descending: false), 'added');
      expect(sortOf(DocumentSortField.title, descending: false), 'title');
      expect(sortOf(DocumentSortField.title, descending: true), '-title');
    });

    test('sends filters in the Instance format and leaves out empty ones', () {
      final query = DocumentQuery(
        text: ' invoice ',
        tags: const TagFilter([5, 7]),
        correspondentIds: const [3],
        documentTypeIds: const [1, 4],
        created: DayRange(
          from: DateTime(2026, 1, 2),
          to: DateTime(2026, 12, 31),
        ),
        added: DayRange(from: DateTime(2026, 3, 4)),
        libraryId: 3,
      );

      expect(paperlessAiDocumentQueryParameters(query), {
        'sort': '-created',
        'q': 'invoice',
        'tags': '5,7',
        'correspondent': '3',
        'documentType': '1,4',
        'createdFrom': '2026-01-02',
        'createdTo': '2026-12-31',
        'addedFrom': '2026-03-04',
        'library': '3',
      });
    });

    test('queries with the same values are equal', () {
      expect(
        const DocumentQuery(tags: TagFilter([1, 2])),
        DocumentQuery(tags: TagFilter([1, 2].toList())),
      );
      expect(
        const DocumentQuery().copyWith(
          sort: const DocumentSort(DocumentSortField.title, descending: false),
        ),
        isNot(const DocumentQuery()),
      );
    });
  });

  test('a tag colour that is no #rrggbb is left out', () async {
    instance.tags = const [FakeMetadataItem(5, 'Invoice', color: 'teal')];

    final metadata = await repository().fetchMetadata();

    expect(metadata.tag(5)!.color, isNull);
  });

  test('a missing thumbnail is reported and not cached', () async {
    instance.documents = const [FakeDocument(42, hasThumbnail: false)];

    await expectLater(
      repository().thumbnail(42),
      throwsA(isA<NotFoundError>()),
    );
    expect(cache.entries, isEmpty);
  });

  test('a ZIP download holds at most 1000 Documents', () {
    expect(repository().maxZipDocuments, 1000);
  });

  test('downloadZip requests GET /api/documents/download with ids and original=true', () async {
    final tempDir = await Directory.systemTemp.createTemp('repo_zip_test');
    addTearDown(() => tempDir.delete(recursive: true));
    final target = File('${tempDir.path}${Platform.pathSeparator}docs.zip');

    final result = await repository().downloadZip([12, 34], target: target);

    expect(result.file.path, target.path);
    expect(result.fileName, instance.zipDownloadFileName);
    expect(await target.readAsBytes(), instance.zipDownloadBytes);
    final req = instance.requests.single;
    expect(req.method, 'GET');
    expect(req.uri.path, '/api/documents/download');
    expect(req.uri.queryParameters, {'ids': '12,34', 'original': 'true'});
  });
  group('Share Links', () {
    setUp(() {
      instance
        ..shareLinks = true
        ..documents = const [FakeDocument(42, hasArchive: true)];
    });

    test('the detail says whether an archived PDF exists', () async {
      expect((await repository().fetchDocument(42)).hasArchive, isTrue);

      instance.documents = const [FakeDocument(42)];
      expect((await repository().fetchDocument(42)).hasArchive, isFalse);
    });

    test('lists the Share Links of a Document', () async {
      instance.shareLinkRecords = [
        {
          'id': 7,
          'documentId': 42,
          'url': 'https://fake.instance/share/abc',
          'createdAt': 1732800000000,
          'createdBy': 'alice',
          'expiresAt': 1733404800000,
          'expired': false,
          'fileVersion': 'original',
          'downloads': 2,
          'lastAccessAt': 1732810000000,
        },
        {
          'id': 8,
          'documentId': 43,
          'url': 'https://fake.instance/share/other',
          'createdAt': 1732800000000,
        },
      ];

      final links = await shareLinks().fetchShareLinks(42);

      expect(links, hasLength(1));
      final link = links.single;
      expect(link.id, 7);
      expect(link.documentId, 42);
      expect(link.url, 'https://fake.instance/share/abc');
      expect(link.createdAt, DateTime.utc(2024, 11, 28, 13, 20));
      expect(link.createdBy, 'alice');
      expect(link.expiresAt, DateTime.utc(2024, 12, 5, 13, 20));
      expect(link.expired, isFalse);
      expect(link.fileVersion, ShareLinkFileVersion.original);
      expect(link.downloads, 2);
      expect(link.lastAccessAt, isNotNull);
    });

    test('leaves out links without an http(s) URL', () {
      expect(
        parsePaperlessAiShareLink({
          'id': 1,
          'documentId': 42,
          'url': 'javascript:alert(1)',
          'createdAt': 1,
        }),
        isNull,
      );
    });

    test('a link without expiry is valid until revoked', () {
      final link = parsePaperlessAiShareLink({
        'id': 1,
        'documentId': 42,
        'url': 'https://fake.instance/share/x',
        'createdAt': 1,
        'expiresAt': null,
      })!;

      expect(link.expiresAt, isNull);
      expect(link.expired, isFalse);
      expect(link.fileVersion, ShareLinkFileVersion.archive);
      expect(link.downloads, 0);
    });

    test('creates a link that expires after some days', () async {
      final link = await shareLinks().createShareLink(
        42,
        expiresInDays: 7,
        fileVersion: ShareLinkFileVersion.original,
      );

      expect(instance.shareLinkRequests.single, {
        'expiresInDays': 7,
        'fileVersion': 'original',
      });
      expect(link.documentId, 42);
      expect(link.fileVersion, ShareLinkFileVersion.original);
      expect(link.expiresAt, DateTime.utc(2026, 12, 8, 9));
    });

    test('creates a link valid until revoked', () async {
      final link = await shareLinks().createShareLink(42);

      expect(instance.shareLinkRequests.single, {
        'expiresAt': null,
        'fileVersion': 'archive',
      });
      expect(link.expiresAt, isNull);
    });

    test('creating fails when share links are switched off', () {
      instance.shareLinks = false;

      expect(
        shareLinks().createShareLink(42, expiresInDays: 7),
        throwsA(isA<ForbiddenError>()),
      );
    });

    test('revokes a link', () async {
      final repo = shareLinks();
      final link = await repo.createShareLink(42, expiresInDays: 1);

      await repo.revokeShareLink(link.id);

      expect(await repo.fetchShareLinks(42), isEmpty);
    });
  });

  group('editing metadata', () {
    test('a bulk answer without a result is not taken for success', () {
      expect(
        () => parsePaperlessAiBulkEditResult([1, 2], 'OK'),
        throwsA(isA<NotPaperlessAiError>()),
      );
    });

    test(
      'sends only the changed fields, by name, and returns the result',
      () async {
        final detail = (await repository().updateDocument(
          42,
          DocumentUpdate(
            title: 'Power bill',
            created: DateTime(2026, 9, 30),
            correspondent: const MetadataChange(null),
            tags: const ['Tax'],
          ),
        )).document;

        expect(instance.documentEditRequests.single, {
          'title': 'Power bill',
          'created': '2026-09-30',
          'correspondent': null,
          'tags': ['Tax'],
        });
        expect(detail.title, 'Power bill');
        expect(detail.created, DateTime(2026, 9, 30));
        expect(detail.correspondentId, isNull);
        expect(detail.documentTypeId, 1);
        expect(detail.tagIds, [7]);
      },
    );

    test('moves a Document to another Library', () async {
      await repository().updateDocument(42, const DocumentUpdate(libraryId: 2));

      expect(instance.documentEditRequests.single, {'libraryId': 2});
    });

    test(
      'bulk edit sends the change and reports the failed Documents',
      () async {
        instance
          ..documents = const [FakeDocument(1), FakeDocument(2)]
          ..failEditIds = {2};

        final result = await repository().bulkEdit(
          [1, 2],
          const DocumentBulkEdit(
            addTags: ['Urgent'],
            removeTags: ['Tax'],
            documentType: MetadataChange('Bill'),
          ),
        );

        expect(instance.bulkEditRequests.single, {
          'addTags': ['Urgent'],
          'removeTags': ['Tax'],
          'documentType': 'Bill',
        });
        expect(result.succeeded, [1]);
        expect(result.failed, [2]);
        expect(result.firstError, 'Not allowed to change this document');
        expect(
          (await repository().fetchDocument(1)).tagIds,
          unorderedEquals([5, 8]),
        );
      },
    );
  });

  group('Document Notes', () {
    setUp(() {
      instance
        ..version = '4.8.1'
        ..documents = const [FakeDocument(42)];
    });

    test('lists the notes of a Document', () async {
      instance.noteRecords[42] = [
        {
          'id': 2,
          'text': 'Follow-up call scheduled',
          'createdAt': 1732900000000,
          'author': 'Bob',
          'canDelete': false,
        },
        {
          'id': 1,
          'text': 'Paid by bank transfer',
          'createdAt': 1732800000000,
          'user': {'id': 2, 'username': 'alice', 'displayName': 'Alice'},
          'author': 'Alice',
          'canDelete': true,
        },
      ];

      final notes = await notesRepository().fetchNotes(42);

      expect(notes, hasLength(2));
      expect(notes[0].id, 2);
      expect(notes[0].author, 'Bob');
      expect(notes[0].canDelete, isFalse);
      expect(notes[1].id, 1);
      expect(notes[1].text, 'Paid by bank transfer');
      expect(notes[1].author, 'Alice');
      expect(notes[1].canDelete, isTrue);
    });

    test('adds a note and returns the updated list', () async {
      final notes = await notesRepository().addNote(42, 'Paid on 2 April');

      expect(instance.noteRequests.single, {'text': 'Paid on 2 April'});
      expect(notes, hasLength(1));
      expect(notes.single.text, 'Paid on 2 April');
      expect(notes.single.canDelete, isTrue);
    });

    test('deletes a note', () async {
      final repo = notesRepository();
      final created = await repo.addNote(42, 'Temporary note');

      await repo.deleteNote(42, created.single.id);

      expect(await repo.fetchNotes(42), isEmpty);
    });
  });

  group('Share Links overview (GET /api/share-links)', () {
    setUp(() {
      instance
        ..shareLinks = true
        ..shareLinkList = true
        ..documents = const [
          FakeDocument(1, title: 'Tax Return 2025', libraryId: 1),
          FakeDocument(2, title: 'Rental Contract', libraryId: 1),
          FakeDocument(3, title: 'Read-only Doc', libraryId: 3),
        ]
        ..shareLinkRecords = [
          {
            'id': 10,
            'documentId': 1,
            'url': 'https://fake.instance/share/a',
            'createdAt': 1732900000000,
            'createdBy': 'alice',
            'expiresAt': 1733500000000,
            'expired': false,
            'fileVersion': 'archive',
            'downloads': 3,
            'lastAccessAt': 1732950000000,
          },
          {
            'id': 11,
            'documentId': 2,
            'url': 'https://fake.instance/share/b',
            'createdAt': 1732850000000,
            'createdBy': 'bob',
            'expiresAt': null,
            'expired': false,
            'fileVersion': 'original',
            'downloads': 0,
            'lastAccessAt': null,
          },
          {
            'id': 12,
            'documentId': 1,
            'url': 'https://fake.instance/share/old',
            'createdAt': 1732000000000,
            'createdBy': 'alice',
            'expiresAt': 1732100000000,
            'expired': true,
            'fileVersion': 'archive',
            'downloads': 1,
            'lastAccessAt': 1732050000000,
          },
          {
            'id': 13,
            'documentId': 3,
            'url': 'https://fake.instance/share/ro',
            'createdAt': 1732990000000,
            'createdBy': 'owner',
            'expiresAt': null,
            'expired': false,
            'fileVersion': 'archive',
            'downloads': 0,
            'lastAccessAt': null,
          },
        ];
    });

    test(
      'fetches active links with documentTitle, libraryId and cursor paging',
      () async {
        final repo = shareLinks();

        final first = await repo.fetchAllShareLinks(expired: false, limit: 1);
        expect(first.count, 2);
        expect(first.items, hasLength(1));
        expect(first.items.single.id, 10);
        expect(first.items.single.documentTitle, 'Tax Return 2025');
        expect(first.items.single.libraryId, 1);
        expect(first.nextCursor, isNotNull);

        final second = await repo.fetchAllShareLinks(
          expired: false,
          cursor: first.nextCursor,
          limit: 1,
        );
        expect(second.items, hasLength(1));
        expect(second.items.single.id, 11);
        expect(second.items.single.documentTitle, 'Rental Contract');
        expect(second.items.single.libraryId, 1);
        expect(second.nextCursor, isNull);
      },
    );

    test('filters expired links when expired is true', () async {
      final page = await shareLinks().fetchAllShareLinks(expired: true);

      expect(page.count, 1);
      expect(page.items, hasLength(1));
      expect(page.items.single.id, 12);
      expect(page.items.single.expired, isTrue);
      expect(page.items.single.documentTitle, 'Tax Return 2025');
      expect(page.nextCursor, isNull);
    });
  });
}
