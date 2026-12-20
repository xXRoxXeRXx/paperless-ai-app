import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/upload/data/paperless_ai/paperless_ai_upload_repository.dart';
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

  UploadRepository repository() => PaperlessAiUploadRepository(
    client: InstanceClient(
      url: InstanceUrl.parse(FakeInstance.baseUrl),
      apiKey: FakeInstance.validKey,
      httpAdapter: instance,
    ),
  );

  setUp(() => instance = FakeInstance());

  test('sends the file as multipart with the Idempotency-Key and reports the '
      'stored Document', () async {
    final progress = <double>[];

    final result = await repository().upload(
      _pdf('Letter.pdf'),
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
    expect(upload.fields, isEmpty);
    expect(progress.last, 1.0);
  });

  test(
    'sends the Library as libraryId, and leaves it out by default',
    () async {
      await repository().upload(
        _pdf('Company.pdf'),
        idempotencyKey: 'key-library',
        libraryId: 1,
      );
      await repository().upload(
        _pdf('Default.pdf'),
        idempotencyKey: 'key-none',
      );

      expect(instance.uploads.first.fields['libraryId'], ['1']);
      final stored = instance.documents.reversed.take(2).toList();
      expect(stored.map((d) => d.libraryId), [null, 1]);
      expect(instance.uploads.last.fields.containsKey('libraryId'), isFalse);
    },
  );

  test('the Instance refuses a Library that is gone or not writable', () async {
    final gone = await repository().upload(
      _pdf('Gone.pdf'),
      idempotencyKey: 'key-gone',
      libraryId: 99,
    );
    expect(gone, isA<UploadRejected>());

    await expectLater(
      repository().upload(
        _pdf('ReadOnly.pdf'),
        idempotencyKey: 'key-read-only',
        libraryId: 3,
      ),
      throwsA(isA<ForbiddenError>()),
    );
  });

  test(
    'cancelling the token before upload throws InstanceRequestCancelled',
    () async {
      final token = InstanceCancelToken()..cancel();

      await expectLater(
        repository().upload(
          _pdf('a.pdf'),
          idempotencyKey: 'k',
          cancelToken: token,
        ),
        throwsA(isA<InstanceRequestCancelled>()),
      );
      expect(instance.uploads, isEmpty);
    },
  );

  test('reports a duplicate with the existing Document', () async {
    instance.uploadOutcome = (_) => FakeUploadOutcome.duplicate;

    final result = await repository().upload(
      _pdf('a.pdf'),
      idempotencyKey: 'k',
    );

    expect(result, isA<UploadDuplicate>());
    expect((result as UploadDuplicate).documentId, 42);
  });

  test('reports a rejected file with the reason', () async {
    instance.uploadOutcome = (_) => FakeUploadOutcome.rejected;

    final result = await repository().upload(
      _pdf('a.pdf'),
      idempotencyKey: 'k',
    );

    expect(result, isA<UploadRejected>());
    expect((result as UploadRejected).reason, 'Unsupported file type');
  });

  test('reports a file the Instance failed to store', () async {
    instance.uploadOutcome = (_) => FakeUploadOutcome.failed;

    final result = await repository().upload(
      _pdf('a.pdf'),
      idempotencyKey: 'k',
    );

    expect(result, isA<UploadFailed>());
  });

  test('Companion Mode reports the file as forwarded', () async {
    instance.archiveMode = FakeArchiveMode.paperless;

    final result = await repository().upload(
      _pdf('a.pdf'),
      idempotencyKey: 'k',
    );

    expect(result, isA<UploadForwarded>());
  });

  test('a retry with the same Idempotency-Key after a lost answer creates '
      'no second Document and is answered as its duplicate', () async {
    instance.loseNextUploadAnswer = true;
    final before = instance.documents.length;

    await expectLater(
      repository().upload(_pdf('a.pdf'), idempotencyKey: 'same'),
      throwsA(isA<UnreachableError>()),
    );
    final retried = await repository().upload(
      _pdf('a.pdf'),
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
      repository().upload(_pdf('a.pdf'), idempotencyKey: 'k'),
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

      expect(
        await repository().fetchProcessingUpdate(const DocumentTarget(7)),
        isNull,
      );
      final update = await repository().fetchProcessingUpdate(
        const DocumentTarget(8),
      );
      expect(update?.status, ProcessingStatus.skipped);
      expect(update?.documentId, 8);
    },
  );

  test('a task has no Processing Status to follow', () async {
    await expectLater(
      repository().fetchProcessingUpdate(const TaskTarget('uuid-1')),
      throwsA(isA<NotFoundError>()),
    );
  });
}
