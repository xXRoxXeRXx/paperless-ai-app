import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_auth.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/instance/scope_probe.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/library.dart';
import 'package:paperless_ai/core/instance/session_info.dart';

import '../../support/fake_instance.dart';
import '../../support/retry_after_adapter.dart';

void main() {
  late FakeInstance instance;

  InstanceClient clientFor({String key = FakeInstance.validKey}) =>
      InstanceClient(
        url: InstanceUrl.parse(FakeInstance.baseUrl),
        apiKey: key,
        httpAdapter: instance,
      );

  setUp(() => instance = FakeInstance());

  group('libraries', () {
    test("lists the Libraries with the caller's role", () async {
      instance.libraries = const [
        FakeLibrary(id: 1, name: 'Household', role: 'editor'),
        FakeLibrary(id: 4, name: 'Archive'),
      ];

      final libraries = await ScopeProbe(clientFor()).fetchLibraries();

      expect(libraries.map((l) => (l.id, l.name, l.role)), [
        (1, 'Household', LibraryRole.editor),
        (4, 'Archive', null),
      ]);
    });

    test(
      'a missing permission is not announced as a permission error',
      () async {
        instance.keys[FakeInstance.validKey] = instance
            .keys[FakeInstance.validKey]!
            .copyWith(scopes: {'chat'});
        final client = clientFor();
        final announced = <InstanceError>[];
        client.permissionErrors.listen(announced.add);

        await expectLater(
          ScopeProbe(client).fetchLibraries(),
          throwsA(isA<MissingScopeError>()),
        );
        await pumpEventQueue();
        expect(announced, isEmpty);
      },
    );
  });

  group('session', () {
    test(
      'reads version, archive mode and chat from a Built-in Archive',
      () async {
        final session = await InstanceAuth(clientFor()).fetchSession();

        expect(session.version, '4.8.0');
        expect(session.authenticated, isTrue);
        expect(session.archive?.mode, ArchiveMode.builtIn);
        expect(session.archive?.hasLibraries, isTrue);
        expect(session.ragEnabled, isTrue);
        expect(session.user?.role, UserRole.member);
      },
    );

    test('reads Companion Mode without Libraries', () async {
      instance
        ..archiveMode = FakeArchiveMode.paperless
        ..ragEnabled = false;

      final session = await InstanceAuth(clientFor()).fetchSession();

      expect(session.archive?.mode, ArchiveMode.companion);
      expect(session.archive?.hasLibraries, isFalse);
      expect(session.ragEnabled, isFalse);
    });

    test('reports an unknown key as not authenticated', () async {
      final session = await InstanceAuth(
        clientFor(key: 'pai_zzzz9999_wrongwrongwrongwrong'),
      ).fetchSession();

      expect(session.authenticated, isFalse);
    });

    test('sends the key only in the x-api-key header over HTTPS', () async {
      await InstanceAuth(clientFor()).fetchSession();
      await clientFor().getJson('/api/documents');

      for (final request in instance.requests) {
        expect(request.uri.scheme, 'https');
        expect(request.headers['x-api-key'], FakeInstance.validKey);
        expect(request.uri.toString(), isNot(contains(FakeInstance.validKey)));
        expect('${request.data}', isNot(contains(FakeInstance.validKey)));
        expect(request.headers.containsKey('cookie'), isFalse);
      }
    });

    test('a host that is not Paperless-AI is reported as such', () async {
      instance.notPaperlessAi = true;

      expect(
        InstanceAuth(clientFor()).fetchSession(),
        throwsA(isA<NotPaperlessAiError>()),
      );
    });

    test('a redirect to a login page is not followed', () async {
      instance.redirectsToLogin = true;

      await expectLater(
        InstanceAuth(clientFor()).fetchSession(),
        throwsA(isA<NotPaperlessAiError>()),
      );
      expect(instance.requests, hasLength(1));
    });

    test(
      'fetchReachableSession queries /api/session without an API Key',
      () async {
        final client = InstanceClient(
          url: InstanceUrl.parse(FakeInstance.baseUrl),
          httpAdapter: instance,
        );

        final session = await InstanceAuth(client).fetchReachableSession();

        expect(session.version, '4.8.0');
        expect(session.authenticated, isFalse);
        expect(instance.requests.single.uri.path, '/api/session');
        expect(
          instance.requests.single.headers.containsKey('x-api-key'),
          isFalse,
        );
      },
    );

    test('fetchReachableSession rejects Instances older than 4.8.0', () async {
      instance.version = '4.7.9';
      final client = InstanceClient(
        url: InstanceUrl.parse(FakeInstance.baseUrl),
        httpAdapter: instance,
      );

      await expectLater(
        InstanceAuth(client).fetchReachableSession(),
        throwsA(
          isA<UnsupportedVersionError>()
              .having((e) => e.found, 'found', '4.7.9')
              .having((e) => e.minimum, 'minimum', '4.8.0'),
        ),
      );
    });

    test(
      'fetchReachableSession rejects Instances that have not finished setup',
      () async {
        instance.setupRequired = true;
        final client = InstanceClient(
          url: InstanceUrl.parse(FakeInstance.baseUrl),
          httpAdapter: instance,
        );

        await expectLater(
          InstanceAuth(client).fetchReachableSession(),
          throwsA(isA<InstanceNotSetUpError>()),
        );
      },
    );
  });

  group('error mapping', () {
    test('unknown key on a protected route is unauthorized', () async {
      expect(
        clientFor(key: 'pai_zzzz9999_wrongwrongwrongwrong')
            .getJson('/api/documents'),
        throwsA(isA<UnauthorizedError>()),
      );
    });

    test('missing scope names the scope', () async {
      instance.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'chat'});

      expect(
        clientFor().getJson('/api/documents'),
        throwsA(
          isA<MissingScopeError>().having(
            (e) => e.scope,
            'scope',
            ApiKeyScope.read,
          ),
        ),
      );
    });

    test('rate limit carries the retry delay', () async {
      instance.keys[FakeInstance.validKey] = const FakeApiKey(
        rateLimited: true,
        retryAfterSeconds: 12,
      );

      expect(
        clientFor().getJson('/api/documents'),
        throwsA(
          isA<RateLimitedError>().having(
            (e) => e.retryAfter,
            'retryAfter',
            const Duration(seconds: 12),
          ),
        ),
      );
    });

    test(
      'HTTP-date Retry-After is measured against the injected clock',
      () async {
        final now = DateTime.utc(2026, 1, 1, 12);
        final client = InstanceClient(
          url: InstanceUrl.parse(FakeInstance.baseUrl),
          apiKey: FakeInstance.validKey,
          httpAdapter: RetryAfterAdapter(
            HttpDate.format(now.add(const Duration(seconds: 90))),
          ),
          now: () => now,
        );

        await expectLater(
          client.getJson('/api/documents'),
          throwsA(
            isA<RateLimitedError>().having(
              (e) => e.retryAfter,
              'retryAfter',
              const Duration(seconds: 90),
            ),
          ),
        );
      },
    );

    test(
      'forCredentials passes its clock on to the Retry-After wait',
      () async {
        final now = DateTime.utc(2026, 1, 1, 12);
        final client = InstanceClient.forCredentials(
          Credentials(
            url: InstanceUrl.parse(FakeInstance.baseUrl),
            apiKey: FakeInstance.validKey,
          ),
          httpAdapter: RetryAfterAdapter(
            HttpDate.format(now.add(const Duration(seconds: 90))),
          ),
          now: () => now,
        );

        await expectLater(
          client.getJson('/api/documents'),
          throwsA(
            isA<RateLimitedError>().having(
              (e) => e.retryAfter,
              'retryAfter',
              const Duration(seconds: 90),
            ),
          ),
        );
      },
    );

    test('HTTP-date Retry-After in the past waits one second', () async {
      final now = DateTime.utc(2026, 1, 1, 12);
      final client = InstanceClient(
        url: InstanceUrl.parse(FakeInstance.baseUrl),
        apiKey: FakeInstance.validKey,
        httpAdapter: RetryAfterAdapter(
          HttpDate.format(now.subtract(const Duration(minutes: 5))),
        ),
        now: () => now,
      );

      await expectLater(
        client.getJson('/api/documents'),
        throwsA(
          isA<RateLimitedError>().having(
            (e) => e.retryAfter,
            'retryAfter',
            const Duration(seconds: 1),
          ),
        ),
      );
    });

    test('an unparsable Retry-After date carries no delay', () async {
      final client = InstanceClient(
        url: InstanceUrl.parse(FakeInstance.baseUrl),
        apiKey: FakeInstance.validKey,
        httpAdapter: RetryAfterAdapter('soon'),
      );

      await expectLater(
        client.getJson('/api/documents'),
        throwsA(
          isA<RateLimitedError>().having(
            (e) => e.retryAfter,
            'retryAfter',
            isNull,
          ),
        ),
      );
    });

    test('5xx is an internal error', () async {
      instance.serverErrorStatus = 502;

      expect(
        InstanceAuth(clientFor()).fetchSession(),
        throwsA(
          isA<InternalError>().having((e) => e.statusCode, 'statusCode', 502),
        ),
      );
    });

    test('409 is a conflict with its code', () async {
      instance.archiveMode = FakeArchiveMode.paperless;

      expect(
        clientFor().getJson('/api/libraries'),
        throwsA(
          isA<ConflictError>().having(
            (e) => e.code,
            'code',
            'not_supported_by_backend',
          ),
        ),
      );
    });

    test('400 is a bad request', () async {
      expect(
        clientFor().postJson('/api/documents/upload', const {}),
        throwsA(isA<BadRequestError>()),
      );
    });

    test('unknown route is not found', () async {
      expect(clientFor().getJson('/api/nope'), throwsA(isA<NotFoundError>()));
    });

    test('unreachable host', () async {
      instance.networkFailure = FakeNetworkFailure.unreachable;

      expect(
        InstanceAuth(clientFor()).fetchSession(),
        throwsA(isA<UnreachableError>()),
      );
    });

    test('certificate problem', () async {
      instance.networkFailure = FakeNetworkFailure.certificate;

      expect(
        InstanceAuth(clientFor()).fetchSession(),
        throwsA(isA<CertificateError>()),
      );
    });

    test('timeout', () async {
      instance.networkFailure = FakeNetworkFailure.timeout;

      expect(
        InstanceAuth(clientFor()).fetchSession(),
        throwsA(isA<TimeoutError>()),
      );
    });
  });

  group('cursor pagination', () {
    int? idOf(Object? json) => json is Map ? json['id'] as int? : null;

    test('reads every Document page by page, following nextCursor', () async {
      instance.documents = [for (var id = 1; id <= 5; id++) FakeDocument(id)];
      final client = clientFor();

      final first = await client.getPage(
        '/api/documents',
        limit: 2,
        parseItem: idOf,
      );
      final second = await client.getPage(
        '/api/documents',
        limit: 2,
        cursor: first.nextCursor,
        parseItem: idOf,
      );
      final last = await client.getPage(
        '/api/documents',
        limit: 2,
        cursor: second.nextCursor,
        parseItem: idOf,
      );

      expect(first.items, [1, 2]);
      expect(second.items, [3, 4]);
      expect(last.items, [5]);
      expect(first.isLast, isFalse);
      expect(last.isLast, isTrue);
      expect(last.nextCursor, isNull);
    });

    test('always sends limit so the Instance uses cursor mode', () async {
      await clientFor().getPage('/api/documents', parseItem: idOf);

      expect(instance.requests.single.uri.queryParameters['limit'], '25');
      expect(
        instance.requests.single.uri.queryParameters.containsKey('cursor'),
        isFalse,
      );
    });

    test('keeps filters next to the cursor', () async {
      instance.documents = [for (var id = 1; id <= 3; id++) FakeDocument(id)];
      final first = await clientFor().getPage(
        '/api/documents',
        limit: 1,
        query: {'sort': '-created'},
        parseItem: idOf,
      );
      await clientFor().getPage(
        '/api/documents',
        limit: 1,
        cursor: first.nextCursor,
        query: {'sort': '-created'},
        parseItem: idOf,
      );

      final sent = instance.requests.last.uri.queryParameters;
      expect(sent['sort'], '-created');
      expect(sent['cursor'], first.nextCursor);
    });

    test('a cursor the Instance rejects is a bad request with its code', () {
      expect(
        clientFor().getPage('/api/documents', cursor: 'stale', parseItem: idOf),
        throwsA(
          isA<BadRequestError>().having(
            (e) => e.code,
            'code',
            'invalid_cursor',
          ),
        ),
      );
    });

    test('an answer without results is not a Paperless-AI list', () {
      expect(
        clientFor().getPage('/api/session', parseItem: idOf),
        throwsA(isA<NotPaperlessAiError>()),
      );
    });
  });

  test('errors never contain the API Key', () async {
    final errors = <Object>[];
    for (final setup in <void Function()>[
      () => instance.networkFailure = FakeNetworkFailure.unreachable,
      () => instance.networkFailure = FakeNetworkFailure.certificate,
      () => instance.networkFailure = FakeNetworkFailure.timeout,
      () => instance.serverErrorStatus = 500,
      () => instance.keys[FakeInstance.validKey] = const FakeApiKey(
        rateLimited: true,
      ),
    ]) {
      instance = FakeInstance();
      setup();
      try {
        await clientFor().getJson('/api/documents');
      } catch (e) {
        errors.add(e);
      }
    }

    expect(errors, hasLength(5));
    for (final error in errors) {
      expect(error, isA<InstanceError>());
      expect(error.toString(), isNot(contains(FakeInstance.validKey)));
    }
  });

  group('binary files', () {
    test('fetches thumbnail bytes with the key only in the header', () async {
      instance.documents = const [FakeDocument(42)];

      final file = await clientFor().getBinary('/api/documents/42/thumb');

      expect(file.bytes, FakeInstance.thumbnailBytes(42));
      expect(file.contentType, 'image/png');
      final request = instance.requests.single;
      expect(request.uri.path, '/api/documents/42/thumb');
      expect(request.headers['x-api-key'], FakeInstance.validKey);
      expect(request.uri.toString(), isNot(contains(FakeInstance.validKey)));
      expect(request.uri.queryParameters, isEmpty);
    });

    test('an unknown Document is not found', () async {
      instance.documents = const [FakeDocument(42)];

      await expectLater(
        clientFor().getBinary('/api/documents/7/thumb'),
        throwsA(isA<NotFoundError>()),
      );
    });

    test('a key without the read scope gets the scope error', () async {
      instance.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'chat'});

      await expectLater(
        clientFor().getBinary('/api/documents/42/thumb'),
        throwsA(isA<MissingScopeError>()),
      );
    });

    test('a server error is reported with its status', () async {
      instance.serverErrorStatus = 502;

      await expectLater(
        clientFor().getBinary('/api/documents/42/thumb'),
        throwsA(isA<InternalError>()),
      );
    });

    test('caps oversized error bodies at 64 KB before decoding', () async {
      final oversizedJson =
          '{"padding":"${'a' * (64 * 1024)}","code":"after_cap"}';
      final client = InstanceClient(
        url: InstanceUrl.parse(FakeInstance.baseUrl),
        apiKey: FakeInstance.validKey,
        httpAdapter: _FixedResponseAdapter.bytes(
          statusCode: 409,
          contentType: 'application/json',
          bytes: Uint8List.fromList(oversizedJson.codeUnits),
        ),
      );

      await expectLater(
        client.getBinary('/api/documents/42/file'),
        throwsA(isA<ConflictError>().having((e) => e.code, 'code', isNull)),
      );
    });

    test('does not decode body text on 2xx binary responses', () async {
      final rawBytes = Uint8List.fromList([0xFF, 0xFE, 0x00, 0x80, 0x25, 0x50]);
      final client = InstanceClient(
        url: InstanceUrl.parse(FakeInstance.baseUrl),
        apiKey: FakeInstance.validKey,
        httpAdapter: _FixedResponseAdapter.bytes(
          statusCode: 200,
          contentType: 'application/pdf',
          bytes: rawBytes,
        ),
        decodeErrorBytes: (_) => fail('must not decode body text on 2xx'),
      );

      final file = await client.getBinary('/api/documents/42/file');

      expect(file.bytes, rawBytes);
      expect(file.contentType, 'application/pdf');
    });
  });

  group('event streams', () {
    test('streams the answer text as it arrives, split as sent', () async {
      instance.chatChunks = ['data: {"type":"del', 'ta","text":"Hi"}\n\n'];

      final chunks = await clientFor().postEventStream('/api/rag/chat', {
        'question': 'Hello?',
      }).toList();

      expect(chunks.join(), 'data: {"type":"delta","text":"Hi"}\n\n');
      final request = instance.requests.single;
      expect(request.method, 'POST');
      expect(request.data, {'question': 'Hello?'});
      expect(request.headers['accept'], 'text/event-stream');
    });

    test('an error answer before the stream is thrown as usual', () async {
      instance.ragEnabled = false;

      await expectLater(
        clientFor().postEventStream('/api/rag/chat', {'question': 'q'}).first,
        throwsA(isA<ConflictError>().having((e) => e.code, 'code', isNull)),
      );
    });

    test('a missing AI provider is a conflict with its code', () async {
      instance.aiConfigured = false;

      await expectLater(
        clientFor().postEventStream('/api/rag/chat', {'question': 'q'}).first,
        throwsA(
          isA<ConflictError>().having((e) => e.code, 'code', 'not_configured'),
        ),
      );
    });

    test('rate limiting carries the retry delay', () async {
      instance.keys[FakeInstance.validKey] = const FakeApiKey(
        rateLimited: true,
      );

      await expectLater(
        clientFor().postEventStream('/api/rag/chat', {'question': 'q'}).first,
        throwsA(
          isA<RateLimitedError>().having(
            (e) => e.retryAfter,
            'retryAfter',
            const Duration(seconds: 12),
          ),
        ),
      );
    });

    test('a missing chat permission is announced', () async {
      instance.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'read'});
      final client = clientFor();
      final announced = <InstanceError>[];
      client.permissionErrors.listen(announced.add);

      await expectLater(
        client.postEventStream('/api/rag/chat', {'question': 'q'}).first,
        throwsA(isA<MissingScopeError>()),
      );
      await pumpEventQueue();
      expect(announced, hasLength(1));
    });

    test('an unreachable Instance is a network error', () async {
      instance.networkFailure = FakeNetworkFailure.unreachable;

      await expectLater(
        clientFor().postEventStream('/api/rag/chat', {'question': 'q'}).first,
        throwsA(isA<UnreachableError>()),
      );
    });

    test('cancelling closes the connection', () async {
      final controller = StreamController<String>();
      instance.chatStream = controller;
      final received = <String>[];
      final subscription = clientFor()
          .postEventStream('/api/rag/chat', {'question': 'q'})
          .listen(received.add);
      controller.add(FakeSse.delta('A'));
      await pumpEventQueue();

      await subscription.cancel();
      await pumpEventQueue();

      expect(received.join(), FakeSse.delta('A'));
      expect(instance.chatCancellations, 1);
    });

    test('a connection that breaks while streaming is a network error, '
        'and the stream ends', () async {
      final controller = StreamController<String>();
      instance.chatStream = controller;
      final errors = <Object>[];
      final ended = Completer<void>();
      clientFor()
          .postEventStream('/api/rag/chat', {'question': 'q'})
          .listen(null, onError: errors.add, onDone: ended.complete);
      controller.add(FakeSse.delta('A'));
      await pumpEventQueue();

      controller.addError(const SocketException('Connection reset'));
      await pumpEventQueue();

      expect(errors.single, isA<UnreachableError>());
      expect(ended.isCompleted, isTrue);
    });

    test('cancelling before the answer arrives sends nothing more', () async {
      final subscription = clientFor()
          .postEventStream('/api/rag/chat', {'question': 'q'})
          .listen((_) => fail('no data expected'));

      await subscription.cancel();
      await pumpEventQueue();
    });

    test('caps oversized non-2xx error streams at 64 KB and cancels without draining', () async {
      const chunkSize = 8 * 1024;
      var cancelled = false;
      final controller = StreamController<Uint8List>(
        onCancel: () => cancelled = true,
      );

      final client = InstanceClient(
        url: InstanceUrl.parse(FakeInstance.baseUrl),
        apiKey: FakeInstance.validKey,
        httpAdapter: _FixedResponseAdapter.stream(
          statusCode: 409,
          contentType: 'application/json',
          stream: controller.stream,
        ),
      );

      final future = client.postEventStream('/api/rag/chat', {
        'question': 'q',
      }).first;

      // Feed 8 x 8 KB = 64 KB, leaving the stream open (unbounded) with the
      // rest of the JSON never sent. _readText must stop at 64 KB and cancel.
      const prefix = '{"padding":"';
      controller.add(
        Uint8List.fromList([
          ...prefix.codeUnits,
          ...List.filled(chunkSize - prefix.length, 0x61),
        ]),
      );
      for (var i = 1; i < 8; i++) {
        controller.add(Uint8List.fromList(List.filled(chunkSize, 0x61)));
      }

      await expectLater(
        future,
        throwsA(isA<ConflictError>().having((e) => e.code, 'code', isNull)),
      );
      expect(cancelled, isTrue);
    });

    test('a wrong content type is not Paperless-AI, and the connection is '
        'closed by the time the error arrives', () async {
      var cancelled = false;
      final controller = StreamController<Uint8List>(
        onCancel: () => cancelled = true,
      );
      addTearDown(controller.close);
      final client = InstanceClient(
        url: InstanceUrl.parse(FakeInstance.baseUrl),
        apiKey: FakeInstance.validKey,
        httpAdapter: _FixedResponseAdapter.stream(
          statusCode: 200,
          contentType: 'text/html',
          stream: controller.stream,
        ),
      );

      final errors = <Object>[];
      var closedOnError = false;
      final ended = Completer<void>();
      client
          .postEventStream('/api/rag/chat', {'question': 'q'})
          .listen(
            (_) => fail('no data expected'),
            onError: (Object e) {
              errors.add(e);
              closedOnError = cancelled;
            },
            onDone: ended.complete,
          );
      await ended.future;

      expect(errors.single, isA<NotPaperlessAiError>());
      expect(closedOnError, isTrue);
    });

    test('handles multi-byte UTF-8 split across the 64 KB error cap', () async {
      // Place a 3-byte UTF-8 sequence (U+20AC '€') starting at byte 65535
      // so the 64 KB cap slices through the middle of the character.
      final bytes = Uint8List.fromList([
        ...List.filled(64 * 1024 - 1, 0x61),
        0xE2,
        0x82,
        0xAC,
      ]);
      final client = InstanceClient(
        url: InstanceUrl.parse(FakeInstance.baseUrl),
        apiKey: FakeInstance.validKey,
        httpAdapter: _FixedResponseAdapter.stream(
          statusCode: 400,
          contentType: 'application/json',
          stream: Stream.value(bytes),
        ),
      );

      await expectLater(
        client.postEventStream('/api/rag/chat', {'question': 'q'}).first,
        throwsA(isA<BadRequestError>()),
      );
    });
  });

  group('sign in', () {
    InstanceClient unauthenticatedClient() => InstanceClient(
      url: InstanceUrl.parse(FakeInstance.baseUrl),
      httpAdapter: instance,
    );

    test('POST /api/auth/token sends username, password and deviceName without scopes', () async {
      final result = await InstanceAuth(unauthenticatedClient()).signIn(
        username: FakeInstance.validUsername,
        password: FakeInstance.validPassword,
        deviceName: 'Pixel 8',
      );

      expect(result, isA<SignInSuccess>());
      final apiKey = (result as SignInSuccess).apiKey;
      expect(apiKey, isNotEmpty);
      expect(result.toString(), isNot(contains(apiKey)));

      final request = instance.requests.single;
      expect(request.method, 'POST');
      expect(request.uri.path, '/api/auth/token');
      expect(request.headers.containsKey('x-api-key'), isFalse);
      expect(request.data, {
        'username': FakeInstance.validUsername,
        'password': FakeInstance.validPassword,
        'deviceName': 'Pixel 8',
      });
      expect((request.data as Map).containsKey('scopes'), isFalse);
    });

    test('wrong credentials throw InvalidCredentialsError', () async {
      await expectLater(
        InstanceAuth(unauthenticatedClient()).signIn(
          username: FakeInstance.validUsername,
          password: 'wrong-password',
          deviceName: 'Pixel 8',
        ),
        throwsA(isA<InvalidCredentialsError>()),
      );
    });

    test(
      'disabled password sign-in throws PasswordSignInDisabledError',
      () async {
        instance.passwordLoginEnabled = false;

        await expectLater(
          InstanceAuth(unauthenticatedClient()).signIn(
            username: FakeInstance.validUsername,
            password: FakeInstance.validPassword,
            deviceName: 'Pixel 8',
          ),
          throwsA(isA<PasswordSignInDisabledError>()),
        );
      },
    );

    test(
      'rate-limited sign-in throws RateLimitedError with retryAfter',
      () async {
        instance
          ..signInRateLimited = true
          ..signInRetryAfterSeconds = 45;

        await expectLater(
          InstanceAuth(unauthenticatedClient()).signIn(
            username: FakeInstance.validUsername,
            password: FakeInstance.validPassword,
            deviceName: 'Pixel 8',
          ),
          throwsA(
            isA<RateLimitedError>().having(
              (e) => e.retryAfter,
              'retryAfter',
              const Duration(seconds: 45),
            ),
          ),
        );
      },
    );

    test('returns SignInTwoFactorRequired with redacted ticket when 2FA is enabled', () async {
      instance.twoFactorRequired = true;

      final result = await InstanceAuth(unauthenticatedClient()).signIn(
        username: FakeInstance.validUsername,
        password: FakeInstance.validPassword,
        deviceName: 'Pixel 8',
      );

      expect(result, isA<SignInTwoFactorRequired>());
      final ticket = (result as SignInTwoFactorRequired).ticket;
      expect(ticket, isNotEmpty);
      expect(result.toString(), isNot(contains(ticket)));
    });

    test('verifyTwoFactor sends ticket and code to POST /api/auth/token and returns issued API Key', () async {
      instance.twoFactorRequired = true;
      final challenge = await InstanceAuth(unauthenticatedClient()).signIn(
        username: FakeInstance.validUsername,
        password: FakeInstance.validPassword,
        deviceName: 'Pixel 8',
      ) as SignInTwoFactorRequired;

      final verified = await InstanceAuth(unauthenticatedClient())
          .verifyTwoFactor(
            ticket: challenge.ticket,
            code: FakeInstance.validTwoFactorCode,
          );

      expect(verified.apiKey, isNotEmpty);
      expect(verified.toString(), isNot(contains(verified.apiKey)));
      final request = instance.requests.last;
      expect(request.method, 'POST');
      expect(request.uri.path, '/api/auth/token');
      expect(request.headers.containsKey('x-api-key'), isFalse);
      expect(request.data, {
        'ticket': challenge.ticket,
        'code': FakeInstance.validTwoFactorCode,
      });
    });

    test('verifyTwoFactor throws InvalidTwoFactorCodeError on wrong code and allows retry', () async {
      instance.twoFactorRequired = true;
      final challenge = await InstanceAuth(unauthenticatedClient()).signIn(
        username: FakeInstance.validUsername,
        password: FakeInstance.validPassword,
        deviceName: 'Pixel 8',
      ) as SignInTwoFactorRequired;

      await expectLater(
        InstanceAuth(unauthenticatedClient())
            .verifyTwoFactor(ticket: challenge.ticket, code: '000000'),
        throwsA(isA<InvalidTwoFactorCodeError>()),
      );

      final verified = await InstanceAuth(unauthenticatedClient())
          .verifyTwoFactor(
            ticket: challenge.ticket,
            code: FakeInstance.validTwoFactorCode,
          );
      expect(verified.apiKey, isNotEmpty);
    });

    test(
      'verifyTwoFactor throws TwoFactorTicketExpiredError when ticket expired',
      () async {
        instance.twoFactorRequired = true;
        final challenge = await InstanceAuth(unauthenticatedClient()).signIn(
          username: FakeInstance.validUsername,
          password: FakeInstance.validPassword,
          deviceName: 'Pixel 8',
        ) as SignInTwoFactorRequired;
        instance.twoFactorTicketExpired = true;

        await expectLater(
          InstanceAuth(unauthenticatedClient()).verifyTwoFactor(
            ticket: challenge.ticket,
            code: FakeInstance.validTwoFactorCode,
          ),
          throwsA(isA<TwoFactorTicketExpiredError>()),
        );
      },
    );

    test('verifyTwoFactor throws TwoFactorLockedError on lockout', () async {
      instance
        ..twoFactorRequired = true
        ..twoFactorMaxAttempts = 2;
      final challenge = await InstanceAuth(unauthenticatedClient()).signIn(
        username: FakeInstance.validUsername,
        password: FakeInstance.validPassword,
        deviceName: 'Pixel 8',
      ) as SignInTwoFactorRequired;

      await expectLater(
        InstanceAuth(unauthenticatedClient())
            .verifyTwoFactor(ticket: challenge.ticket, code: '000000'),
        throwsA(isA<InvalidTwoFactorCodeError>()),
      );
      await expectLater(
        InstanceAuth(unauthenticatedClient())
            .verifyTwoFactor(ticket: challenge.ticket, code: '111111'),
        throwsA(isA<TwoFactorLockedError>()),
      );
    });

    test(
      'verifyTwoFactor throws RateLimitedError with retryAfter on HTTP 429',
      () async {
        instance.twoFactorRequired = true;
        final challenge = await InstanceAuth(unauthenticatedClient()).signIn(
          username: FakeInstance.validUsername,
          password: FakeInstance.validPassword,
          deviceName: 'Pixel 8',
        ) as SignInTwoFactorRequired;
        instance
          ..signInRateLimited = true
          ..signInRetryAfterSeconds = 30;

        await expectLater(
          InstanceAuth(unauthenticatedClient()).verifyTwoFactor(
            ticket: challenge.ticket,
            code: FakeInstance.validTwoFactorCode,
          ),
          throwsA(
            isA<RateLimitedError>().having(
              (e) => e.retryAfter,
              'retryAfter',
              const Duration(seconds: 30),
            ),
          ),
        );
      },
    );
  });

  group('sign out', () {
    test(
      'DELETE /api/auth/token revokes the active API Key on the Instance',
      () async {
        final client = clientFor();

        await InstanceAuth(client).signOut();

        final request = instance.requests.single;
        expect(request.method, 'DELETE');
        expect(request.uri.path, '/api/auth/token');
        expect(request.headers['x-api-key'], FakeInstance.validKey);

        await expectLater(
          client.getJson('/api/documents'),
          throwsA(isA<UnauthorizedError>()),
        );
      },
    );

    test('revokes an API Key even when it has no scopes', () async {
      instance.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {});
      final client = clientFor();

      await InstanceAuth(client).signOut();

      expect(instance.keys.containsKey(FakeInstance.validKey), isFalse);
    });

    test(
      'unknown or already-revoked API Key throws UnauthorizedError',
      () async {
        await expectLater(
          InstanceAuth(clientFor(key: 'pai_zzzz9999_wrongwrongwrongwrong'))
              .signOut(),
          throwsA(isA<UnauthorizedError>()),
        );
      },
    );

    test('404 from DELETE /api/auth/token throws NotFoundError', () async {
      instance.failRequest = (r) =>
          r.method == 'DELETE' && r.uri.path == '/api/auth/token' ? 404 : null;

      await expectLater(
        InstanceAuth(clientFor()).signOut(),
        throwsA(isA<NotFoundError>()),
      );
    });

    test('network failure throws UnreachableError', () async {
      instance.networkFailure = FakeNetworkFailure.unreachable;

      await expectLater(
        InstanceAuth(clientFor()).signOut(),
        throwsA(isA<UnreachableError>()),
      );
    });
  });

  group('downloadStream', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('download_stream_test');
    });

    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    test(
      'streams response chunks to target file and parses filename',
      () async {
        final chunks = StreamController<Uint8List>();
        instance
          ..zipDownloadStream = chunks
          ..zipDownloadFileName = 'documents-2026-12-01.zip';
        final target = File('${tempDir.path}${Platform.pathSeparator}out.zip');
        final progress = <(int, int)>[];

        final future = clientFor().downloadStream(
          '/api/documents/download',
          target: target,
          query: {'ids': '1,2', 'original': 'true'},
          onProgress: (received, total) => progress.add((received, total)),
        );

        chunks.add(Uint8List.fromList([1, 2, 3]));
        await Future<void>.delayed(Duration.zero);
        chunks.add(Uint8List.fromList([4, 5]));
        await chunks.close();

        final result = await future;
        expect(result.file.path, target.path);
        expect(result.contentType, 'application/zip');
        expect(result.fileName, 'documents-2026-12-01.zip');
        expect(await target.readAsBytes(), [1, 2, 3, 4, 5]);
        expect(progress, [(3, -1), (5, -1)]);
      },
    );

    test('cancelling mid-stream deletes partial file and throws '
        'InstanceRequestCancelled', () async {
      final chunks = StreamController<Uint8List>();
      instance.zipDownloadStream = chunks;
      final target = File(
        '${tempDir.path}${Platform.pathSeparator}partial.zip',
      );
      final token = InstanceCancelToken();
      final firstChunk = Completer<void>();

      final future = clientFor().downloadStream(
        '/api/documents/download',
        target: target,
        query: {'ids': '1,2'},
        cancelToken: token,
        onProgress: (_, _) {
          if (!firstChunk.isCompleted) firstChunk.complete();
        },
      );

      chunks.add(Uint8List.fromList([1, 2, 3]));
      await firstChunk.future;
      token.cancel();

      await expectLater(future, throwsA(isA<InstanceRequestCancelled>()));
      expect(target.existsSync(), isFalse);
      expect(instance.zipDownloadCancellations, 1);
    });

    test('non-2xx error maps to InstanceError and leaves no file', () async {
      final target = File('${tempDir.path}${Platform.pathSeparator}err.zip');

      await expectLater(
        clientFor().downloadStream('/api/documents/download', target: target),
        throwsA(isA<BadRequestError>()),
      );
      expect(target.existsSync(), isFalse);
    });

    test(
      'HTML response throws NotPaperlessAiError and leaves no file',
      () async {
        final target = File('${tempDir.path}${Platform.pathSeparator}html.zip');
        final client = InstanceClient(
          url: InstanceUrl.parse(FakeInstance.baseUrl),
          apiKey: FakeInstance.validKey,
          httpAdapter: _FixedResponseAdapter.bytes(
            statusCode: 200,
            contentType: 'text/html; charset=utf-8',
            bytes: Uint8List.fromList('<html>login</html>'.codeUnits),
          ),
        );

        await expectLater(
          client.downloadStream('/api/documents/download', target: target),
          throwsA(isA<NotPaperlessAiError>()),
        );
        expect(target.existsSync(), isFalse);
      },
    );
  });
}

/// Answers every request with a fixed byte or streamed body, status and content type.
class _FixedResponseAdapter implements HttpClientAdapter {
  _FixedResponseAdapter.bytes({
    required this.statusCode,
    required this.contentType,
    required Uint8List bytes,
  }) : _buildBody = (() => ResponseBody.fromBytes(
         bytes,
         statusCode,
         headers: {
           Headers.contentTypeHeader: [contentType],
         },
       ));

  _FixedResponseAdapter.stream({
    required this.statusCode,
    required this.contentType,
    required Stream<Uint8List> stream,
  }) : _buildBody = (() => ResponseBody(
         stream,
         statusCode,
         headers: {
           Headers.contentTypeHeader: [contentType],
         },
       ));

  final int statusCode;
  final String contentType;
  final ResponseBody Function() _buildBody;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => _buildBody();

  @override
  void close({bool force = false}) {}
}
