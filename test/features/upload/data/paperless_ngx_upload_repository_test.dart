import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart' show RequestOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_client.dart';
import 'package:paperless_ai/features/upload/data/paperless_ngx/paperless_ngx_upload_repository.dart';
import 'package:paperless_ai/features/upload/data/upload_repository.dart';

import '../../../support/fake_ngx_instance.dart';

UploadFile _pdf(String name) => UploadFile.fromBytes(
  Uint8List.fromList(utf8.encode('%PDF-1.4 $name')),
  name: name,
);

void main() {
  late FakeNgxInstance ngx;

  UploadRepository repository() => PaperlessNgxUploadRepository(
    client: PaperlessNgxClient(
      url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
      token: FakeNgxInstance.validToken,
      httpAdapter: ngx,
    ),
  );

  setUp(() => ngx = FakeNgxInstance());

  test('posts the file as the multipart field document and reports it as '
      'handed on, with progress', () async {
    final progress = <double>[];

    final result = await repository().upload(
      _pdf('Letter.pdf'),
      idempotencyKey: 'key-1',
      onProgress: progress.add,
    );

    expect(result, isA<UploadForwarded>());
    final upload = ngx.uploads.single;
    expect(upload.fileName, 'Letter.pdf');
    expect(upload.contentType, 'application/pdf');
    expect(upload.length, _pdf('Letter.pdf').length);
    expect(progress, isNotEmpty);
    expect(progress.last, 1);
    final request = ngx.requests.single;
    expect(request.uri.path, '/api/documents/post_document/');
    expect(request.method, 'POST');
  });

  test('sends no Idempotency-Key, which Paperless-ngx ignores', () async {
    await repository().upload(_pdf('Letter.pdf'), idempotencyKey: 'key-1');

    final headers = ngx.requests.single.headers.keys.map(
      (k) => k.toLowerCase(),
    );
    expect(headers, isNot(contains('idempotency-key')));
  });

  test('a file Paperless-ngx refuses is rejected with its reason', () async {
    final result = await repository().upload(
      UploadFile.fromBytes(Uint8List.fromList([1, 2, 3]), name: 'tool.exe'),
      idempotencyKey: 'key-2',
    );

    expect(result, isA<UploadRejected>());
    expect((result as UploadRejected).reason, contains('Unsupported'));
    expect(ngx.uploads, isEmpty);
  });

  test('a server error is thrown for the queue to offer a retry', () async {
    ngx.serverErrorStatus = 502;
    await expectLater(
      repository().upload(_pdf('Letter.pdf'), idempotencyKey: 'key-3'),
      throwsA(isA<InternalError>()),
    );
  });

  test('a user without the add permission is forbidden', () async {
    ngx.users[0] = FakeNgxUser(
      id: 3,
      username: FakeNgxInstance.validUsername,
      password: FakeNgxInstance.validPassword,
      token: FakeNgxInstance.validToken,
      permissions: {'documents.view_document'},
    );
    await expectLater(
      repository().upload(_pdf('Letter.pdf'), idempotencyKey: 'key-4'),
      throwsA(isA<ForbiddenError>()),
    );
  });

  for (final version in [9, 10]) {
    group('on API version $version', () {
      setUp(() => ngx.apiVersions = {version});

      Future<String> upload() async {
        final result = await repository().upload(
          _pdf('Letter.pdf'),
          idempotencyKey: 'key-$version',
        );
        return ((result as UploadForwarded).target! as TaskTarget).taskId;
      }

      test('a running task has no Processing Status yet', () async {
        final taskId = await upload();
        expect(
          await repository().fetchProcessingUpdate(TaskTarget(taskId)),
          isNull,
        );
      });

      test('a finished task names its Document', () async {
        final taskId = await upload();
        ngx.finishTask(taskId, relatedDocument: '42');

        final update = await repository().fetchProcessingUpdate(
          TaskTarget(taskId),
        );
        expect(update?.status, ProcessingStatus.processed);
        expect(update?.documentId, 42);
      });

      test('a duplicate is skipped, with the Document it duplicates', () async {
        final taskId = await upload();
        ngx.finishTaskAsDuplicate(taskId, 7);

        final update = await repository().fetchProcessingUpdate(
          TaskTarget(taskId),
        );
        expect(update?.status, ProcessingStatus.skipped);
        expect(update?.documentId, 7);
      });

      test('a failed task is failed', () async {
        final taskId = await upload();
        ngx.finishTask(taskId, status: 'FAILURE', result: 'Broken PDF');

        final update = await repository().fetchProcessingUpdate(
          TaskTarget(taskId),
        );
        expect(update?.status, ProcessingStatus.failed);
        expect(update?.documentId, isNull);
      });

      test('an unknown task is none', () async {
        expect(
          await repository().fetchProcessingUpdate(TaskTarget('nope')),
          isNull,
        );
      });
    });
  }

  group('a retry after a lost answer', () {
    List<RequestOptions> lookups() => [
      for (final r in ngx.requests)
        if (r.method == 'GET' && r.uri.path == '/api/documents/') r,
    ];

    /// Posts Letter.pdf, whose answer is lost although the Instance took
    /// it; returns its task.
    /// A repository whose client has had an answer naming the release, as
    /// the app's has by the time it retries.
    Future<UploadRepository> connected() async {
      final client = PaperlessNgxClient(
        url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
        token: FakeNgxInstance.validToken,
        httpAdapter: ngx,
      );
      await client.getJson('/api/ui_settings/');
      return PaperlessNgxUploadRepository(client: client);
    }

    Future<String> lostUpload(UploadRepository repo) async {
      ngx.loseNextUploadAnswer = true;
      await expectLater(
        repo.upload(_pdf('Letter.pdf'), idempotencyKey: 'key'),
        throwsA(isA<UnreachableError>()),
      );
      return ngx.uploads.single.taskId;
    }

    for (final (release, versions, checksum) in [
      ('2.20.0', {9}, md5),
      ('3.0.0', {9, 10}, sha256),
    ]) {
      group('on Paperless-ngx $release', () {
        setUp(() {
          ngx.version = release;
          ngx.apiVersions = versions;
        });

        test('a first upload looks nothing up', () async {
          await repository().upload(_pdf('Letter.pdf'), idempotencyKey: 'k');
          expect(lookups(), isEmpty);
        });

        test('answers the Document the first attempt stored and posts '
            'nothing', () async {
          final repo = await connected();
          final document = ngx.consumeTask(await lostUpload(repo))!;

          final result = await repo.upload(
            _pdf('Letter.pdf'),
            idempotencyKey: 'key',
            afterLostAnswer: true,
          );

          expect(result, isA<UploadDuplicate>());
          expect((result as UploadDuplicate).documentId, document.id);
          expect(ngx.uploads, hasLength(1));
          expect(ngx.documents, hasLength(1));
          final lookup = lookups().single;
          expect(
            lookup.uri.queryParameters['checksum__iexact'],
            '${checksum.convert(ngx.uploads.single.bytes)}',
          );
        });

        test('posts again when the first attempt stored nothing', () async {
          final repo = await connected();
          await lostUpload(repo);

          final result = await repo.upload(
            _pdf('Letter.pdf'),
            idempotencyKey: 'key',
            afterLostAnswer: true,
          );

          expect(result, isA<UploadForwarded>());
          expect(ngx.uploads, hasLength(2));
        });
      });
    }

    test('without the lookup, Paperless-ngx 3.x consumes the file twice by '
        'default', () async {
      ngx
        ..version = '3.0.0'
        ..apiVersions = {9, 10};
      final repo = repository();
      ngx.consumeTask(await lostUpload(repo));
      final again = await repo.upload(_pdf('Letter.pdf'), idempotencyKey: 'k');
      ngx.consumeTask(
        ((again as UploadForwarded).target! as TaskTarget).taskId,
      );

      expect(ngx.documents, hasLength(2));
    });

    test('with an unknown release, both checksums are looked up', () async {
      final taskId = await lostUpload(repository());
      final document = ngx.consumeTask(taskId)!;

      // A new client has had no answer naming the release yet.
      final result = await repository().upload(
        _pdf('Letter.pdf'),
        idempotencyKey: 'key',
        afterLostAnswer: true,
      );

      expect((result as UploadDuplicate).documentId, document.id);
      expect(lookups(), hasLength(2), reason: 'SHA-256 first, then MD5');
      expect(ngx.uploads, hasLength(1));
    });

    test('without the permission to view Documents, posts again', () async {
      ngx.users[0] = FakeNgxUser(
        id: 3,
        username: FakeNgxInstance.validUsername,
        password: FakeNgxInstance.validPassword,
        token: FakeNgxInstance.validToken,
        permissions: {'documents.add_document'},
      );
      final repo = repository();
      ngx.consumeTask(await lostUpload(repo));

      final result = await repo.upload(
        _pdf('Letter.pdf'),
        idempotencyKey: 'key',
        afterLostAnswer: true,
      );

      expect(result, isA<UploadForwarded>());
      expect(ngx.uploads, hasLength(2));
    });
  });

  group('parsePaperlessNgxTask', () {
    test('a v9 duplicate without a Document number is skipped', () {
      final update = parsePaperlessNgxTask({
        'status': 'FAILURE',
        'result': 'Letter.pdf: Not consuming Letter.pdf: It is a duplicate.',
      });
      expect(update?.status, ProcessingStatus.skipped);
      expect(update?.documentId, isNull);
    });

    test('a v9 duplicate on 2.x names its Document as (#N)', () {
      final update = parsePaperlessNgxTask({
        'status': 'FAILURE',
        'result':
            'Bill.pdf: Not consuming Bill.pdf: It is a duplicate of '
            'Bill (#12)',
      });
      expect(update?.status, ProcessingStatus.skipped);
      expect(update?.documentId, 12);
    });

    test('a v10 duplicate is read from result_data', () {
      final update = parsePaperlessNgxTask({
        'status': 'failure',
        'result_data': {'duplicate_of': 5, 'duplicate_in_trash': true},
        'related_document_ids': [5],
      });
      expect(update?.status, ProcessingStatus.skipped);
      expect(update?.documentId, 5);
    });

    test('another v10 failure is failed', () {
      for (final resultData in [
        null,
        <String, Object?>{},
        {'duplicate_of': null},
        {'error': 'OCR failed'},
      ]) {
        final update = parsePaperlessNgxTask({
          'status': 'failure',
          'result_data': resultData,
          'related_document_ids': <int>[],
        });
        expect(update?.status, ProcessingStatus.failed, reason: '$resultData');
        expect(update?.documentId, isNull);
      }
    });
  });

  test('a Document has no Processing Status to follow', () async {
    await expectLater(
      repository().fetchProcessingUpdate(const DocumentTarget(1)),
      throwsA(isA<NotFoundError>()),
    );
    expect(ngx.requests, isEmpty);
  });
}
