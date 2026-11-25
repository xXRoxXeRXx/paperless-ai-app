import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/session_info.dart';

import '../../support/fake_instance.dart';

void main() {
  late FakeInstance instance;

  InstanceClient clientFor({String key = FakeInstance.validKey}) =>
      InstanceClient(
        url: InstanceUrl.parse(FakeInstance.baseUrl),
        apiKey: key,
        httpAdapter: instance,
      );

  setUp(() => instance = FakeInstance());

  group('session', () {
    test(
      'reads version, archive mode and chat from a Built-in Archive',
      () async {
        final session = await clientFor().fetchSession();

        expect(session.version, '4.5.2');
        expect(session.authenticated, isTrue);
        expect(session.archive?.mode, ArchiveMode.builtIn);
        expect(session.archive?.hasLibraries, isTrue);
        expect(session.ragEnabled, isTrue);
        expect(session.user?.role, 'member');
      },
    );

    test('reads Companion Mode without Libraries', () async {
      instance
        ..archiveMode = FakeArchiveMode.paperless
        ..ragEnabled = false;

      final session = await clientFor().fetchSession();

      expect(session.archive?.mode, ArchiveMode.companion);
      expect(session.archive?.hasLibraries, isFalse);
      expect(session.ragEnabled, isFalse);
    });

    test('reports an unknown key as not authenticated', () async {
      final session = await clientFor(key: 'pai_zzzz9999_wrongwrongwrongwrong')
          .fetchSession();

      expect(session.authenticated, isFalse);
    });

    test('sends the key only in the x-api-key header over HTTPS', () async {
      await clientFor().fetchSession();
      await clientFor().checkReadAccess();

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

      expect(clientFor().fetchSession(), throwsA(isA<NotPaperlessAiError>()));
    });

    test('a redirect to a login page is not followed', () async {
      instance.redirectsToLogin = true;

      await expectLater(
        clientFor().fetchSession(),
        throwsA(isA<NotPaperlessAiError>()),
      );
      expect(instance.requests, hasLength(1));
    });
  });

  group('error mapping', () {
    test('unknown key on a protected route is unauthorized', () async {
      expect(
        clientFor(key: 'pai_zzzz9999_wrongwrongwrongwrong').checkReadAccess(),
        throwsA(isA<UnauthorizedError>()),
      );
    });

    test('missing scope names the scope', () async {
      instance.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'chat'});

      expect(
        clientFor().checkReadAccess(),
        throwsA(
          isA<MissingScopeError>().having((e) => e.scope, 'scope', 'read'),
        ),
      );
    });

    test('rate limit carries the retry delay', () async {
      instance.keys[FakeInstance.validKey] = const FakeApiKey(
        rateLimited: true,
        retryAfterSeconds: 12,
      );

      expect(
        clientFor().checkReadAccess(),
        throwsA(
          isA<RateLimitedError>().having(
            (e) => e.retryAfter,
            'retryAfter',
            const Duration(seconds: 12),
          ),
        ),
      );
    });

    test('5xx is a server error', () async {
      instance.serverErrorStatus = 502;

      expect(
        clientFor().fetchSession(),
        throwsA(
          isA<ServerError>().having((e) => e.statusCode, 'statusCode', 502),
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

      expect(clientFor().fetchSession(), throwsA(isA<UnreachableError>()));
    });

    test('certificate problem', () async {
      instance.networkFailure = FakeNetworkFailure.certificate;

      expect(clientFor().fetchSession(), throwsA(isA<CertificateError>()));
    });

    test('timeout', () async {
      instance.networkFailure = FakeNetworkFailure.timeout;

      expect(clientFor().fetchSession(), throwsA(isA<TimeoutError>()));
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
        await clientFor().checkReadAccess();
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
}
