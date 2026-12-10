import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_client.dart'
    show InstanceCancelToken, InstanceRequestCancelled;
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_client.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_errors.dart';
import 'package:paperless_ai/core/upload/upload_file.dart';

import '../../support/fake_ngx_instance.dart';

void main() {
  late FakeNgxInstance instance;

  PaperlessNgxClient clientFor({String? token = FakeNgxInstance.validToken}) =>
      PaperlessNgxClient(
        url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
        token: token,
        httpAdapter: instance,
      );

  setUp(() {
    instance = FakeNgxInstance()
      ..documents = [
        for (var id = 1; id <= 5; id++)
          FakeNgxDocument(id: id, title: 'Document $id'),
      ];
  });

  group('requests', () {
    test('send the API Token and pin API version 9', () async {
      await clientFor().getJson('/api/ui_settings/');

      final headers = instance.requests.single.headers;
      expect(headers['authorization'], 'Token ${FakeNgxInstance.validToken}');
      expect(headers['accept'], 'application/json; version=9');
    });

    test('get the trailing slash Django needs', () async {
      final json = await clientFor().getJson('/api/ui_settings');

      expect(instance.requests.single.uri.path, '/api/ui_settings/');
      expect((json! as Map)['user'], isA<Map<Object?, Object?>>());
    });

    test('the client for some credentials uses their API Token', () async {
      final client = PaperlessNgxClient.forCredentials(
        Credentials(
          url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
          apiKey: FakeNgxInstance.validToken,
          instanceType: InstanceType.paperlessNgx,
        ),
        httpAdapter: instance,
      );

      await client.getJson('/api/ui_settings/');

      expect(
        instance.requests.single.headers['authorization'],
        'Token ${FakeNgxInstance.validToken}',
      );
    });

    test('fetch binaries with their content type', () async {
      final thumb = await clientFor().getBinary('/api/documents/2/thumb/');

      expect(thumb.bytes, FakeNgxInstance.thumbnailBytes(2));
      expect(thumb.contentType, 'image/webp');
    });

    test('upload a file as multipart and return the task id', () async {
      final answer = await clientFor().postMultipart(
        '/api/documents/post_document/',
        files: [
          (
            'document',
            UploadFile.fromBytes(
              Uint8List.fromList('%PDF-1.4'.codeUnits),
              name: 'scan.pdf',
            ),
          ),
        ],
      );

      expect(answer, instance.uploads.single.taskId);
      expect(instance.uploads.single.fileName, 'scan.pdf');
    });

    test('a cancelled upload is not sent', () async {
      final cancel = InstanceCancelToken()..cancel();

      await expectLater(
        clientFor().postMultipart(
          '/api/documents/post_document/',
          files: [
            ('document', UploadFile.fromBytes(Uint8List(1), name: 'a.pdf')),
          ],
          cancelToken: cancel,
        ),
        throwsA(isA<InstanceRequestCancelled>()),
      );
      expect(instance.uploads, isEmpty);
    });
  });

  group('pages', () {
    test('map page numbers onto the cursor of the next page', () async {
      final client = clientFor();

      final first = await client.getPage(
        '/api/documents/',
        parseItem: (json) => (json! as Map)['id'] as int,
        limit: 2,
      );
      final second = await client.getPage(
        '/api/documents/',
        parseItem: (json) => (json! as Map)['id'] as int,
        cursor: first.nextCursor,
        limit: 2,
      );
      final last = await client.getPage(
        '/api/documents/',
        parseItem: (json) => (json! as Map)['id'] as int,
        cursor: second.nextCursor,
        limit: 2,
      );

      expect(first.items, [1, 2]);
      expect(first.count, 5);
      expect(first.nextCursor, '2');
      expect(second.items, [3, 4]);
      expect(second.nextCursor, '3');
      expect(last.items, [5]);
      expect(last.isLast, isTrue);
      final params = [for (final r in instance.requests) r.uri.queryParameters];
      expect(params.first, {'page_size': '2'});
      expect(params[1], {'page_size': '2', 'page': '2'});
    });

    test('an answer that is no page is not taken for one', () {
      expect(
        clientFor().getPage('/api/ui_settings/', parseItem: (json) => json),
        throwsA(isA<NotPaperlessAiError>()),
      );
    });
  });

  group('errors', () {
    test('a wrong API Token is unauthorized', () {
      expect(
        clientFor(token: 'nope').getJson('/api/ui_settings/'),
        throwsA(isA<UnauthorizedError>()),
      );
    });

    test('a missing permission is forbidden and announced', () async {
      instance.users[0] = const FakeNgxUser(
        id: 3,
        username: FakeNgxInstance.validUsername,
        password: FakeNgxInstance.validPassword,
        token: FakeNgxInstance.validToken,
        permissions: {},
      );
      final client = clientFor();
      final announced = <InstanceError>[];
      client.permissionErrors.listen(announced.add);

      await expectLater(
        client.getJson('/api/documents/'),
        throwsA(
          isA<ForbiddenError>().having(
            (e) => e.message,
            'message',
            'You do not have permission to perform this action.',
          ),
        ),
      );
      await pumpEventQueue();
      expect(announced, [isA<ForbiddenError>()]);
    });

    test('a quiet request does not announce a permission error', () async {
      instance.failRequest = (_) => 403;
      final client = clientFor();
      final announced = <InstanceError>[];
      client.permissionErrors.listen(announced.add);

      await expectLater(
        client.getJson('/api/ui_settings/', quiet: true),
        throwsA(isA<ForbiddenError>()),
      );
      await pumpEventQueue();
      expect(announced, isEmpty);
    });

    test('an unknown Document is not found', () {
      expect(
        clientFor().getJson('/api/documents/99/'),
        throwsA(isA<NotFoundError>()),
      );
    });

    test('an Instance without API version 9 is unsupported', () {
      instance.apiVersions = {1, 2, 3, 4, 5, 6, 7};

      expect(
        clientFor().getJson('/api/ui_settings/'),
        throwsA(
          isA<UnsupportedPaperlessNgxVersionError>().having(
            (e) => e.minimum,
            'minimum',
            '2.16.0',
          ),
        ),
      );
    });

    test('an Instance of Paperless-ngx 3 accepts API version 9', () async {
      instance.apiVersions = {9, 10};

      expect(await clientFor().getJson('/api/ui_settings/'), isA<Map>());
    });
  });

  group('API version', () {
    List<String?> accepts() => [
      for (final r in instance.requests) r.headers['accept'] as String?,
    ];

    test('stays 9 on an Instance that offers no newer one', () async {
      final client = clientFor();
      await client.getJson('/api/ui_settings/');
      await client.getJson('/api/documents/');

      expect(accepts(), everyElement('application/json; version=9'));
      expect(client.apiVersion, 9);
    });

    test('becomes 10 once the Instance offers it', () async {
      instance.apiVersions = {for (var v = 1; v <= 10; v++) v};
      final client = clientFor();
      await client.getJson('/api/ui_settings/');
      await client.getJson('/api/documents/');

      expect(accepts(), [
        'application/json; version=9',
        'application/json; version=10',
      ]);
      expect(client.apiVersion, 10);
      expect(instance.servedApiVersions, [9, 10]);
    });

    test('a newer API than 10 is spoken as 10', () async {
      instance.apiVersions = {9, 10, 11};
      final client = clientFor();
      await client.getJson('/api/ui_settings/');

      expect(client.apiVersion, 10);
    });

    test('an Instance without version 9 is asked again with 10', () async {
      instance.apiVersions = {10};
      final client = clientFor();

      expect(await client.getJson('/api/ui_settings/'), isA<Map>());
      expect(accepts(), [
        'application/json; version=9',
        'application/json; version=10',
      ]);
      expect(client.apiVersion, 10);

      await client.getJson('/api/documents/');
      expect(accepts().last, 'application/json; version=10');
    });

    test('falls back to 9 when the Instance drops 10', () async {
      instance.apiVersions = {9, 10};
      final client = clientFor();
      await client.getJson('/api/ui_settings/');
      expect(client.apiVersion, 10);

      instance.apiVersions = {9};
      expect(await client.getJson('/api/documents/'), isA<Map>());
      expect(client.apiVersion, 9);
    });

    test('an Instance offering neither 9 nor 10 is unsupported', () {
      instance.apiVersions = {11};

      expect(
        clientFor().getJson('/api/ui_settings/'),
        throwsA(isA<UnsupportedPaperlessNgxVersionError>()),
      );
    });

    test('a rejected body carries the DRF message', () async {
      await expectLater(
        clientFor(token: null).postJson('/api/token/', {
          'username': FakeNgxInstance.validUsername,
          'password': 'wrong',
        }),
        throwsA(
          isA<BadRequestError>()
              .having((e) => e.statusCode, 'statusCode', 400)
              .having(
                (e) => e.message,
                'message',
                'Unable to log in with provided credentials.',
              ),
        ),
      );
    });

    test('a redirect is not taken for an answer', () {
      instance.behindProxyLogin = true;

      expect(
        clientFor().getJson('/api/ui_settings/'),
        throwsA(isA<NotPaperlessAiError>()),
      );
    });

    test('a server error is an internal error', () {
      instance.serverErrorStatus = 502;

      expect(
        clientFor().getJson('/api/ui_settings/'),
        throwsA(
          isA<InternalError>().having((e) => e.statusCode, 'statusCode', 502),
        ),
      );
    });

    test('a conflict and a rate limit map like on Paperless-AI', () async {
      instance.failRequest = (_) => 409;
      await expectLater(
        clientFor().getJson('/api/ui_settings/'),
        throwsA(isA<ConflictError>()),
      );
      instance.failRequest = (_) => 429;
      await expectLater(
        clientFor().getJson('/api/ui_settings/'),
        throwsA(isA<RateLimitedError>()),
      );
    });

    for (final (failure, error) in [
      (FakeNetworkFailure.unreachable, isA<UnreachableError>()),
      (FakeNetworkFailure.certificate, isA<CertificateError>()),
      (FakeNetworkFailure.timeout, isA<TimeoutError>()),
    ]) {
      test('a network failure ($failure) maps like on Paperless-AI', () {
        instance.networkFailure = failure;

        expect(clientFor().getJson('/api/ui_settings/'), throwsA(error));
      });
    }
  });

  group('error messages', () {
    test('prefer detail, then error, then non_field_errors', () {
      expect(paperlessNgxErrorMessage({'detail': 'Not found.'}), 'Not found.');
      expect(paperlessNgxErrorMessage({'error': 'Bad tag'}), 'Bad tag');
      expect(
        paperlessNgxErrorMessage({
          'non_field_errors': ['MFA code is required'],
        }),
        'MFA code is required',
      );
    });

    test('list field errors as field: message', () {
      expect(
        paperlessNgxErrorMessage({
          'name': ['This field is required.'],
          'color': ['Enter a valid colour.'],
        }),
        'name: This field is required.; color: Enter a valid colour.',
      );
    });

    test('say nothing for a body without a message', () {
      expect(paperlessNgxErrorMessage(null), isNull);
      expect(paperlessNgxErrorMessage({'detail': ''}), isNull);
    });
  });
}
