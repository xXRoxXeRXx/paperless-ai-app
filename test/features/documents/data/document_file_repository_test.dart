import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/documents/data/paperless_ai/paperless_ai_documents_repository.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/documents/data/document.dart';
import 'package:paperless_ai/features/documents/data/documents_repository.dart';

import '../../../support/fake_app_cache.dart';
import '../../../support/fake_instance.dart';

void main() {
  late FakeInstance instance;
  late FakeAppCache cache;

  DocumentsRepository repository() => PaperlessAiDocumentsRepository(
    client: InstanceClient(
      url: InstanceUrl.parse(FakeInstance.baseUrl),
      apiKey: FakeInstance.validKey,
      httpAdapter: instance,
    ),
    cache: cache,
  );

  setUp(() {
    instance = FakeInstance();
    cache = FakeAppCache();
  });

  group('document detail', () {
    test('reads the metadata of one Document', () async {
      instance.documents = const [
        FakeDocument(
          42,
          title: 'Invoice ACME 2026-10',
          created: '2026-10-03',
          added: '2026-10-04T08:12:00.000Z',
          correspondent: 3,
          documentType: 1,
          tags: [5, 7],
          pageCount: 4,
          status: 'failed',
          originalFileName: 'acme.pdf',
        ),
      ];

      final detail = await repository().fetchDocument(42);

      expect(detail.id, 42);
      expect(detail.title, 'Invoice ACME 2026-10');
      expect(detail.created, DateTime(2026, 10, 3));
      expect(detail.added, DateTime.utc(2026, 10, 4, 8, 12).toLocal());
      expect(detail.correspondentId, 3);
      expect(detail.documentTypeId, 1);
      expect(detail.tagIds, [5, 7]);
      expect(detail.pageCount, 4);
      expect(detail.status, ProcessingStatus.failed);
      expect(detail.originalFileName, 'acme.pdf');
    });

    test('an unknown Document is not found', () async {
      expect(
        () => repository().fetchDocument(99),
        throwsA(isA<NotFoundError>()),
      );
    });
  });

  group('document file', () {
    test('is fetched with the key only in the header', () async {
      instance.documents = const [FakeDocument(42)];

      final file = await repository().file(42);

      expect(file.bytes, FakeInstance.fileBytes(instance.documents.single));
      final request = instance.requests.singleWhere(
        (r) => r.uri.path == '/api/documents/42/file',
      );
      expect(request.headers['x-api-key'], FakeInstance.validKey);
      expect(request.uri.toString(), isNot(contains(FakeInstance.validKey)));
    });

    test(
      'is kept in the cache, so opening it again needs no request',
      () async {
        instance.documents = const [FakeDocument(42)];
        await repository().file(42);
        instance.requests.clear();

        final again = await repository().file(42);

        expect(cache.entries.keys, contains('file/42'));
        expect(instance.requests, isEmpty);
        expect(again.isPdf, isTrue);
      },
    );

    test('tells a PDF from an image by its content', () async {
      instance.documents = const [
        FakeDocument(1, mimeType: 'application/pdf'),
        FakeDocument(2, mimeType: 'image/png', originalFileName: 'photo.png'),
      ];

      final pdf = await repository().file(1);
      final image = await repository().file(2);

      expect(pdf.isPdf, isTrue);
      expect(pdf.mimeType, 'application/pdf');
      expect(image.isPdf, isFalse);
      expect(image.mimeType, 'image/png');
    });

    test('a failure is reported and nothing is cached', () async {
      instance.documents = const [FakeDocument(42)];
      instance.failRequest = (r) => r.uri.path.endsWith('/file') ? 500 : null;

      await expectLater(repository().file(42), throwsA(isA<InternalError>()));
      expect(cache.entries, isEmpty);
    });
  });
}
