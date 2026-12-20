import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_transport.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/proxy_headers.dart';

const _baseUrl = 'https://archive.example.com';

/// A protocol with a secret header that maps 3xx to [NotPaperlessAiError],
/// 403 to [ForbiddenError] and everything else to [InternalError].
class _TestProtocol extends InstanceProtocol {
  const _TestProtocol();

  @override
  Map<String, Object?> get headers => {'x-secret': 'top-secret'};

  @override
  String normalizePath(String path) => '$path/';

  @override
  InstanceError mapError({
    required int status,
    required Object? json,
    required String? retryAfter,
    required DateTime Function() now,
  }) {
    if (status >= 300 && status < 400) return const NotPaperlessAiError();
    if (status == 403) return const ForbiddenError();
    return InternalError(statusCode: status);
  }

  @override
  bool isPermissionError(InstanceError error) => error is ForbiddenError;
}

/// Records every request and answers it with [answer], or never when
/// [answer] is null.
class _Adapter implements HttpClientAdapter {
  _Adapter([this.answer]);

  final ResponseBody Function(RequestOptions options)? answer;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(options);
    final answer = this.answer;
    if (answer == null) return Completer<ResponseBody>().future;
    return Future.value(answer(options));
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(int status, String body) => ResponseBody.fromString(
  body,
  status,
  headers: {
    Headers.contentTypeHeader: ['application/json'],
  },
);

/// What nginx answers with `ssl_verify_client on` and no certificate.
ResponseBody _nginxNoCertificate() => ResponseBody.fromString(
  '<html><head><title>400 No required SSL certificate was sent</title>'
  '</head><body><center><h1>400 Bad Request</h1></center><center>No '
  'required SSL certificate was sent</center><hr><center>nginx</center>'
  '</body></html>',
  400,
  headers: {
    Headers.contentTypeHeader: ['text/html'],
  },
);

ResponseBody _html() => ResponseBody.fromString(
  '<html><body>Sign in</body></html>',
  200,
  headers: {
    Headers.contentTypeHeader: ['text/html; charset=utf-8'],
  },
);

void main() {
  late Directory temp;

  InstanceTransport transport(_Adapter adapter) => InstanceTransport(
    url: InstanceUrl.parse(_baseUrl),
    protocol: const _TestProtocol(),
    httpAdapter: adapter,
  );

  test('nginx asking for a client certificate is said so', () async {
    final client = transport(_Adapter((_) => _nginxNoCertificate()));

    await expectLater(
      client.send('GET', '/api/session'),
      throwsA(isA<ClientCertificateRequiredError>()),
    );
    await expectLater(
      client.getBinary('/api/file'),
      throwsA(isA<ClientCertificateRequiredError>()),
    );
  });

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('instance_transport_test');
  });

  tearDown(() async {
    await temp.delete(recursive: true);
  });

  group('HTTPS only', () {
    test('sends over HTTPS with the secret only in a header', () async {
      final adapter = _Adapter((_) => _json(200, '{"ok":true}'));

      final json = await transport(adapter)
          .send('GET', '/api/things', query: {'q': 'x'});

      expect(json, {'ok': true});
      final uri = adapter.requests.single.uri;
      expect(uri.scheme, 'https');
      expect(uri.path, '/api/things/');
      expect(uri.toString(), isNot(contains('top-secret')));
      expect(adapter.requests.single.headers['x-secret'], 'top-secret');
    });

    test('an http:// address needs Allow local HTTP', () {
      expect(
        () => InstanceUrl.parse('http://archive.example.com'),
        throwsA(isA<LocalHttpNotAllowedError>()),
      );
    });
  });

  group('Proxy Headers', () {
    test('go with every request, next to the secret', () async {
      final adapter = _Adapter((_) => _json(200, '{}'));
      final client = InstanceTransport(
        url: InstanceUrl.parse(_baseUrl),
        protocol: const _TestProtocol(),
        proxyHeaders: ProxyHeaders.parse([('X-Proxy-Auth', 'Basic abc')]),
        httpAdapter: adapter,
      );

      await client.send('GET', '/api/things');
      await client.getBinary('/api/file');

      for (final request in adapter.requests) {
        expect(request.headers['X-Proxy-Auth'], 'Basic abc');
        expect(request.headers['x-secret'], 'top-secret');
      }
      expect(adapter.requests.first.uri.toString(), isNot(contains('abc')));
    });

    test('never replace a header of the protocol', () async {
      final adapter = _Adapter((_) => _json(200, '{}'));
      final client = InstanceTransport(
        url: InstanceUrl.parse(_baseUrl),
        protocol: const _TestProtocol(),
        proxyHeaders: ProxyHeaders.parse([('x-secret', 'from-the-proxy')]),
        httpAdapter: adapter,
      );

      await client.send('GET', '/api/things');

      expect(adapter.requests.single.headers['x-secret'], 'top-secret');
    });
  });

  group('no redirects', () {
    test('a redirect is not followed but is the protocol error', () async {
      final adapter = _Adapter(
        (_) => ResponseBody.fromString(
          '',
          302,
          headers: {
            'location': ['https://login.example.com/'],
          },
        ),
      );

      await expectLater(
        transport(adapter).send('GET', '/api/things'),
        throwsA(isA<NotPaperlessAiError>()),
      );
      expect(adapter.requests, hasLength(1));
    });
  });

  group('HTML pages', () {
    test('an HTML page instead of a file is not an answer', () async {
      final adapter = _Adapter((_) => _html());

      await expectLater(
        transport(adapter).getBinary('/api/things/1/file'),
        throwsA(isA<NotPaperlessAiError>()),
      );
    });

    test('an HTML page instead of a download leaves no file', () async {
      final target = File('${temp.path}/download.zip');

      await expectLater(
        transport(_Adapter((_) => _html()))
            .download('POST', '/api/download', target: target, body: const {}),
        throwsA(isA<NotPaperlessAiError>()),
      );
      expect(target.existsSync(), isFalse);
    });

    test('an HTML page instead of JSON is not an answer', () async {
      await expectLater(
        transport(_Adapter((_) => _html())).send('GET', '/api/things'),
        throwsA(isA<NotPaperlessAiError>()),
      );
    });
  });

  group('cancellation', () {
    test('a download cancelled before it starts sends nothing', () async {
      final adapter = _Adapter((_) => _json(200, '{}'));
      final cancel = InstanceCancelToken()..cancel();

      await expectLater(
        transport(adapter).download(
          'GET',
          '/api/things/1/file',
          target: File('${temp.path}/file.pdf'),
          cancelToken: cancel,
        ),
        throwsA(isA<InstanceRequestCancelled>()),
      );
      expect(adapter.requests, isEmpty);
    });

    test('an upload cancelled before it starts sends nothing', () async {
      final adapter = _Adapter((_) => _json(200, '{}'));
      final cancel = InstanceCancelToken()..cancel();

      await expectLater(
        transport(adapter)
            .postMultipart('/api/upload', files: const [], cancelToken: cancel),
        throwsA(isA<InstanceRequestCancelled>()),
      );
      expect(adapter.requests, isEmpty);
    });

    test('cancelling a running download stops it', () async {
      final adapter = _Adapter();
      final cancel = InstanceCancelToken();
      final target = File('${temp.path}/file.pdf');

      final download = transport(adapter).download(
        'GET',
        '/api/things/1/file',
        target: target,
        cancelToken: cancel,
      );
      await pumpEventQueue();
      expect(adapter.requests, hasLength(1));
      cancel.cancel();

      await expectLater(download, throwsA(isA<InstanceRequestCancelled>()));
      expect(target.existsSync(), isFalse);
    });
  });

  group('errors', () {
    test(
      'a permission error is announced unless the request is quiet',
      () async {
        final errors = <(String, String, InstanceError)>[];
        final client = InstanceTransport(
          url: InstanceUrl.parse(_baseUrl),
          protocol: const _TestProtocol(),
          httpAdapter: _Adapter((_) => _json(403, '{}')),
          onError: (method, path, error) => errors.add((method, path, error)),
        );
        final announced = <InstanceError>[];
        final sub = client.permissionErrors.listen(announced.add);

        await expectLater(
          client.send('GET', '/api/quiet', quiet: true),
          throwsA(isA<ForbiddenError>()),
        );
        await expectLater(
          client.send('GET', '/api/loud'),
          throwsA(isA<ForbiddenError>()),
        );
        await pumpEventQueue();

        expect(announced, hasLength(1));
        expect(errors.map((e) => e.$2), ['/api/loud']);
        await sub.cancel();
        client.close();
      },
    );

    test('the protocol may send a request once more', () async {
      final adapter = _Adapter(
        (options) => options.headers['x-try'] == '2'
            ? _json(200, '{"try":2}')
            : _json(500, '{}'),
      );
      final client = InstanceTransport(
        url: InstanceUrl.parse(_baseUrl),
        protocol: const _RetryProtocol(),
        httpAdapter: adapter,
      );

      expect(await client.send('POST', '/api/things', body: const {}), {
        'try': 2,
      });
      expect(adapter.requests.map((r) => r.headers['x-try']), ['1', '2']);
    });
  });
}

/// [_TestProtocol] that sends a failed request once more.
class _RetryProtocol extends _TestProtocol {
  const _RetryProtocol();

  @override
  Future<Response<T>> exchange<T>(InstanceSend<T> send) async {
    final first = await send({'x-try': '1'});
    if ((first.statusCode ?? 0) < 400) return first;
    return send({'x-try': '2'});
  }
}
