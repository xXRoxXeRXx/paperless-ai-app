import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/upload/data/upload_repository.dart';

import '../../../support/fake_instance.dart';

UploadFile _pdf(String name) => UploadFile.fromBytes(
  Uint8List.fromList(utf8.encode('%PDF-1.4 $name')),
  name: name,
);

void main() {
  late FakeInstance instance;

  UploadRepository repository() => UploadRepository(
    client: InstanceClient(
      url: InstanceUrl.parse(FakeInstance.baseUrl),
      apiKey: FakeInstance.validKey,
      httpAdapter: instance,
    ),
  );

  setUp(() => instance = FakeInstance());

  test('sends the file as multipart with the metadata and the '
      'Idempotency-Key, and reports the stored Document', () async {
    final progress = <double>[];

    final result = await repository().upload(
      _pdf('Letter.pdf'),
      UploadMetadata(
        title: 'Electricity bill',
        created: DateTime(2026, 11, 3),
        tagNames: const ['Invoice', 'Tax'],
        correspondentName: 'ACME Corp',
        documentTypeName: 'Bill',
        libraryId: 1,
      ),
      idempotencyKey: 'key-1',
      onProgress: progress.add,
    );

    expect(result, isA<UploadStored>());
    final id = (result as UploadStored).documentId;
    expect(instance.documents.map((d) => d.id), contains(id));
    final upload = instance.uploads.single;
    expect(upload.fileName, 'Letter.pdf');
    expect(upload.contentType, 'application/pdf');
    expect(upload.idempotencyKey, 'key-1');
    expect(upload.fields, {
      'title': ['Electricity bill'],
      'created': ['2026-11-03'],
      'tags': ['Invoice', 'Tax'],
      'correspondent': ['ACME Corp'],
      'documentType': ['Bill'],
      'libraryId': ['1'],
    });
    expect(progress.last, 1.0);
  });

  test('sends no metadata fields that were left empty', () async {
    await repository().upload(
      _pdf('a.pdf'),
      const UploadMetadata(),
      idempotencyKey: 'k',
    );

    expect(instance.uploads.single.fields, isEmpty);
  });

  test('reports a duplicate with the existing Document', () async {
    instance.uploadOutcome = (_) => FakeUploadOutcome.duplicate;

    final result = await repository().upload(
      _pdf('a.pdf'),
      const UploadMetadata(),
      idempotencyKey: 'k',
    );

    expect(result, isA<UploadDuplicate>());
    expect((result as UploadDuplicate).documentId, 42);
  });

  test('reports a rejected file with the reason', () async {
    instance.uploadOutcome = (_) => FakeUploadOutcome.rejected;

    final result = await repository().upload(
      _pdf('a.pdf'),
      const UploadMetadata(),
      idempotencyKey: 'k',
    );

    expect(result, isA<UploadRejected>());
    expect((result as UploadRejected).reason, 'Unsupported file type');
  });

  test('reports a file the Instance failed to store', () async {
    instance.uploadOutcome = (_) => FakeUploadOutcome.failed;

    final result = await repository().upload(
      _pdf('a.pdf'),
      const UploadMetadata(),
      idempotencyKey: 'k',
    );

    expect(result, isA<UploadFailed>());
  });

  test('Companion Mode reports the file as forwarded', () async {
    instance.archiveMode = FakeArchiveMode.paperless;

    final result = await repository().upload(
      _pdf('a.pdf'),
      const UploadMetadata(),
      idempotencyKey: 'k',
    );

    expect(result, isA<UploadForwarded>());
  });

  test('a retry with the same Idempotency-Key after a lost answer creates '
      'no second Document and is answered as its duplicate', () async {
    instance.loseNextUploadAnswer = true;
    final before = instance.documents.length;

    await expectLater(
      repository().upload(
        _pdf('a.pdf'),
        const UploadMetadata(),
        idempotencyKey: 'same',
      ),
      throwsA(isA<UnreachableError>()),
    );
    final retried = await repository().upload(
      _pdf('a.pdf'),
      const UploadMetadata(),
      idempotencyKey: 'same',
    );

    // The Instance names the Document the lost attempt stored.
    expect(
      retried,
      isA<UploadDuplicate>().having(
        (d) => d.documentId,
        'documentId',
        instance.documents.last.id,
      ),
    );
    expect(instance.documents.length, before + 1);
    expect(instance.uploads.map((u) => u.idempotencyKey), ['same', 'same']);
  });

  test('a key without the upload scope gets MissingScopeError', () async {
    instance.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'read'});

    await expectLater(
      repository().upload(
        _pdf('a.pdf'),
        const UploadMetadata(),
        idempotencyKey: 'k',
      ),
      throwsA(isA<MissingScopeError>()),
    );
  });

  test(
    'reads the Processing Status of a Document, null while pending',
    () async {
      instance.documents = const [
        FakeDocument(7, status: null),
        FakeDocument(8, status: 'skipped'),
      ];

      expect(await repository().fetchStatus(7), isNull);
      expect(await repository().fetchStatus(8), ProcessingStatus.skipped);
    },
  );
}
