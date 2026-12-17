import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_auth.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_client.dart';
import 'package:paperless_ai/features/documents/data/document_query.dart';
import 'package:paperless_ai/features/documents/data/document_update.dart';
import 'package:paperless_ai/features/documents/data/documents_repository.dart';
import 'package:paperless_ai/features/documents/data/paperless_ngx/paperless_ngx_document_notes_repository.dart';
import 'package:paperless_ai/features/documents/data/paperless_ngx/paperless_ngx_documents_repository.dart';
import 'package:paperless_ai/features/documents/data/paperless_ngx/paperless_ngx_share_links_repository.dart';
import 'package:paperless_ai/features/metadata/data/metadata_repository.dart';
import 'package:paperless_ai/features/metadata/data/paperless_ngx/paperless_ngx_metadata_repository.dart';
import 'package:paperless_ai/features/trash/data/paperless_ngx/paperless_ngx_trash_repository.dart';
import 'package:paperless_ai/features/upload/data/paperless_ngx/paperless_ngx_upload_repository.dart';
import 'package:paperless_ai/features/upload/data/upload_repository.dart';

import '../support/fake_app_cache.dart';
import '../support/fake_ngx_instance.dart';
import '../support/fake_pinned_documents_store.dart';

/// Every Paperless-ngx feature against an Instance that has dropped API
/// version 9 and speaks only 10: the client is refused once, asks again
/// with 10 and keeps speaking it.
void main() {
  late FakeNgxInstance ngx;
  late PaperlessNgxClient client;

  DocumentsRepository documents() => PaperlessNgxDocumentsRepository(
    client: client,
    cache: FakeAppCache(),
    pinnedDocuments: FakePinnedDocumentsStore(),
  );

  setUp(() {
    ngx = FakeNgxInstance(apiVersions: {10})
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
          tags: [1, 2],
          correspondent: 5,
          notes: [const FakeNgxNote(id: 11, note: 'Paid')],
        ),
        FakeNgxDocument(id: 2, title: 'Rent', tags: [1]),
      ]
      ..shareLinks = [
        const FakeNgxShareLink(id: 1, document: 1, slug: 'forever1'),
      ]
      ..trashed = [
        FakeNgxDocument(
          id: 10,
          title: 'Old invoice',
          owner: null,
          deletedAt: '2026-11-20T14:30:00Z',
        ),
      ];
    client = PaperlessNgxClient(
      url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
      token: FakeNgxInstance.validToken,
      httpAdapter: ngx,
    );
  });

  test('recognises the Instance and signs in', () async {
    final auth = PaperlessNgxAuth(
      PaperlessNgxClient(
        url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
        httpAdapter: ngx,
      ),
    );
    expect(await auth.isPaperlessNgx(), isTrue);
    expect(
      await auth.obtainToken(
        username: FakeNgxInstance.validUsername,
        password: FakeNgxInstance.validPassword,
      ),
      FakeNgxInstance.validToken,
    );
  });

  test('reads the profile after one refused request', () async {
    final profile = await PaperlessNgxAuth(client).fetchProfile();
    expect(profile.notesEnabled, isTrue);
    expect(ngx.servedApiVersions, everyElement(10));
    expect(client.apiVersion, 10);
  });

  test('lists, searches, counts, edits and deletes Documents', () async {
    final repo = documents();
    final page = await repo.fetchPage(const DocumentQuery());
    expect(page.items.map((d) => d.id), containsAll([1, 2]));

    final found = await repo.fetchPage(const DocumentQuery(text: 'rent'));
    expect(found.items.map((d) => d.id), [2]);

    final facets = await repo.fetchFacets(const DocumentQuery(text: 'rent'));
    expect(facets.total, 1);
    expect(facets.tagCount(1), 1);
    expect(facets.tagCount(2), 0);
    expect(facets.approximate, isFalse);

    final saved = (await repo.updateDocument(
      1,
      const DocumentUpdate(title: 'Electricity'),
    )).document;
    expect(saved.title, 'Electricity');

    final bulk = await repo.bulkEdit([
      1,
      2,
    ], const DocumentBulkEdit(addTags: ['Tax']));
    expect(bulk.failed, isEmpty);

    await repo.deleteDocument(2);
    expect(ngx.trashed.map((d) => d.id), contains(2));
    expect(client.apiVersion, 10);
  });

  test('downloads a ZIP and a thumbnail', () async {
    final dir = await Directory.systemTemp.createTemp('ngx_v10_');
    addTearDown(() => dir.delete(recursive: true));
    final zip = await documents().downloadZip([
      1,
    ], target: File('${dir.path}/documents.zip'));
    expect(await zip.file.length(), greaterThan(0));

    expect(await documents().thumbnail(1), FakeNgxInstance.thumbnailBytes(1));
  });

  test('reads and adds notes', () async {
    final repo = PaperlessNgxDocumentNotesRepository(client);
    expect((await repo.fetchNotes(1)).single.text, 'Paid');
    expect(await repo.addNote(1, 'Filed'), hasLength(2));
  });

  test('manages Share Links', () async {
    final repo = PaperlessNgxShareLinksRepository(client);
    expect((await repo.fetchShareLinks(1)).single.id, 1);
    final created = await repo.createShareLink(2, expiresInDays: 7);
    expect(created.url, startsWith('${FakeNgxInstance.baseUrl}/share/'));
    final all = await repo.fetchAllShareLinks();
    expect(all.items, hasLength(2));
    await repo.revokeShareLink(1);
    expect(ngx.shareLinks.map((l) => l.id), isNot(contains(1)));
  });

  test('reads and restores the trash', () async {
    final repo = PaperlessNgxTrashRepository(
      client: client,
      cache: FakeAppCache(),
    );
    expect((await repo.fetchTrash()).items.single.id, 10);
    final result = await repo.restore([10]);
    expect(result.failed, isEmpty);
    expect(ngx.trashed, isEmpty);
  });

  test('reads the metadata', () async {
    final tags = await PaperlessNgxMetadataRepository(client)
        .fetch(MetadataKind.tags);
    expect(tags.map((t) => t.name), ['Invoice', 'Tax']);
  });

  test('uploads a file and follows its task', () async {
    final repo = PaperlessNgxUploadRepository(client: client);
    final result = await repo.upload(
      UploadFile.fromBytes(
        Uint8List.fromList(utf8.encode('%PDF-1.4 Letter')),
        name: 'Letter.pdf',
      ),
      idempotencyKey: 'key-1',
    );
    final target = (result as UploadForwarded).target! as TaskTarget;
    expect(await repo.fetchProcessingUpdate(target), isNull);

    ngx.finishTask(target.taskId, relatedDocument: 3);
    final update = await repo.fetchProcessingUpdate(target);
    expect(update?.status, ProcessingStatus.processed);
    expect(update?.documentId, 3);
  });
}
