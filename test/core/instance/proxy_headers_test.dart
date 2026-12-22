import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/proxy_headers.dart';
import 'package:paperless_ai/core/logging/log_redaction.dart';

Matcher _refused(ProxyHeaderProblem problem, [String name = 'X-Proxy-Auth']) =>
    throwsA(
      isA<InvalidProxyHeaderError>()
          .having((e) => e.problem, 'problem', problem)
          .having((e) => e.name, 'name', name),
    );

void main() {
  group('log redaction masks the values', () {
    test('of a common header, with and without its name', () {
      ProxyHeaders.parse([('X-Proxy-Auth', 'Basic cmVkYWN0OmNvbW1vbg==')]);

      expect(
        redactLogText('X-Proxy-Auth: Basic cmVkYWN0OmNvbW1vbg=='),
        'X-Proxy-Auth: <redacted>',
      );
      expect(
        redactLogText('refused cmVkYWN0OmNvbW1vbg== upstream'),
        'refused <redacted> upstream',
      );
    });

    test('of a stored header with an unusual name', () {
      ProxyHeaders.stored({'Knock-Knock': r'open (sesame) $1+'});

      expect(
        redactLogText(r'{"knock-knock": "open (sesame) $1+", "a": 1}'),
        '{"knock-knock": <redacted>, "a": 1}',
      );
    });

    test('of a short value only after its header name', () {
      ProxyHeaders.parse([('X-Door', '42')]);

      expect(redactLogText('x-door: [42]'), 'x-door: [<redacted>]');
      expect(
        redactLogText('GET /api/documents/42 failed'),
        'GET /api/documents/42 failed',
      );
    });

    test('as a whole when one value contains another', () {
      ProxyHeaders.parse([
        ('X-Inner', 'swordfish'),
        ('X-Outer', 'swordfish-and-more'),
      ]);

      expect(redactLogText('sent swordfish-and-more'), 'sent <redacted>');
    });

    test('without hiding the key another rule looks for', () {
      ProxyHeaders.parse([('X-Gate', 'password'), ('X-Gate-2', 'x-api-key')]);

      expect(redactLogText('password=hunter2'), 'password=<redacted>');
      expect(redactLogText('x-api-key: hunter2'), '<redacted>: <redacted>');
    });

    test('of each part of credentials that hold spaces', () {
      ProxyHeaders.parse([
        ('X-Parts', 'Token s3cr3tcredential, id=1'),
        ('X-Digest', 'Digest username="al1ce-smith", response="6629fae49393"'),
      ]);

      expect(
        redactLogText('refused s3cr3tcredential upstream'),
        'refused <redacted> upstream',
      );
      expect(
        redactLogText('al1ce-smith sent 6629fae49393'),
        '<redacted> sent <redacted>',
      );
    });

    test('as a whole when a shorter value of the same header came first', () {
      ProxyHeaders.parse([('X-Retry', 's3cr3t')]);
      ProxyHeaders.parse([('X-Retry', 's3cr3t-full-1')]);

      expect(redactLogText('X-Retry: s3cr3t-full-1'), 'X-Retry: <redacted>');
      expect(redactLogText('sent s3cr3t-full-1'), 'sent <redacted>');
    });

    test('of an ordinary word only after its header name', () {
      ProxyHeaders.parse([
        ('X-Remote-User', 'paperless'),
        ('X-Remote-Group', 'Basic documents'),
      ]);

      expect(
        redactLogText('X-Remote-User: paperless'),
        'X-Remote-User: <redacted>',
      );
      for (final text in [
        'package:paperless_ai/main.dart 12:3  main',
        'GET /api/documents/12 failed',
      ]) {
        expect(redactLogText(text), text);
      }
    });

    test('of short credentials, whatever the case and spacing', () {
      ProxyHeaders.parse([('X-Short', 'Basic YTpi')]);

      expect(redactLogText('X-Short: basic  YTpi'), 'X-Short: <redacted>');
      expect(redactLogText('sent basic  YTpi on'), 'sent <redacted> on');
    });

    test('written escaped in JSON or percent-encoded', () {
      ProxyHeaders.parse([('X-Escaped', r'open"sesame\1 now')]);

      expect(
        redactLogText(r'{"X-Escaped": "open\"sesame\\1 now", "a": 1}'),
        '{"X-Escaped": <redacted>, "a": 1}',
      );
      for (final written in [
        r'open\"sesame\\1 now',
        'open%22sesame%5C1%20now',
        'open%22sesame%5C1+now',
      ]) {
        expect(redactLogText('sent $written on'), 'sent <redacted> on');
      }
    });

    test('of a long word without its header name', () {
      ProxyHeaders.parse([('X-Phrase', 'correcthorsebattery')]);

      expect(
        redactLogText('refused correcthorsebattery'),
        'refused <redacted>',
      );
    });

    test('after its name in nested or truncated JSON', () {
      ProxyHeaders.parse([('X-Nested', 'openup')]);

      for (final text in [
        r'{\"X-Nested\":\"openup\"}',
        r'{\"X-Nested\":\"openup',
        'X-Nested: "openup',
        "{'X-Nested': 'openup",
      ]) {
        expect(redactLogText(text), isNot(contains('openup')), reason: text);
      }
    });

    test('of the password in user:password on its own', () {
      ProxyHeaders.parse([
        ('X-User', 'alice:s3cr3tpassw0rd'),
        ('X-User-2', 'Plain bob:hunter2 with space'),
      ]);

      expect(redactLogText('bad s3cr3tpassw0rd'), 'bad <redacted>');
      expect(redactLogText('bad hunter2 with space'), 'bad <redacted>');
    });

    test('without cutting short a query string that holds one', () {
      ProxyHeaders.parse([('X-Query', 'queryvalue')]);

      expect(
        redactLogText('GET https://a.example/s?k=queryvalue&q=Invoice failed'),
        'GET https://a.example/s?<redacted> failed',
      );
    });
  });

  group('parsing what the user typed', () {
    test('keeps valid headers in the order entered, trimmed', () {
      final headers = ProxyHeaders.parse([
        (' X-Proxy-Auth ', ' Basic YWxpY2U6c2VjcmV0 '),
        ('CF-Access-Client-Id', 'abc.access'),
      ]);

      expect(headers.headers, {
        'X-Proxy-Auth': 'Basic YWxpY2U6c2VjcmV0',
        'CF-Access-Client-Id': 'abc.access',
      });
      expect(headers.names, ['X-Proxy-Auth', 'CF-Access-Client-Id']);
      expect(headers.isNotEmpty, isTrue);
    });

    test('rows left empty are skipped; none at all is none', () {
      expect(ProxyHeaders.parse([]).isEmpty, isTrue);
      expect(
        identical(ProxyHeaders.parse([('', ' ')]), ProxyHeaders.none),
        isTrue,
      );
    });

    test('a name without a value, or the other way round, is incomplete', () {
      expect(
        () => ProxyHeaders.parse([('X-Proxy-Auth', ' ')]),
        _refused(ProxyHeaderProblem.incomplete),
      );
      expect(
        () => ProxyHeaders.parse([('', 'secret')]),
        _refused(ProxyHeaderProblem.incomplete, ''),
      );
    });

    test('a name with spaces or separators is no header name', () {
      for (final name in ['X Proxy', 'X-Proxy:', 'Prüfung', '(x)']) {
        expect(
          () => ProxyHeaders.parse([(name, 'v')]),
          _refused(ProxyHeaderProblem.invalidName, name),
        );
      }
    });

    test('headers the app sets itself are reserved, in any case', () {
      for (final name in [
        'Authorization',
        'x-api-key',
        'ACCEPT',
        'Content-Type',
        'Host',
      ]) {
        expect(
          () => ProxyHeaders.parse([(name, 'v')]),
          _refused(ProxyHeaderProblem.reservedName, name),
        );
      }
    });

    test('a name entered twice, in any case, is refused', () {
      expect(
        () =>
            ProxyHeaders.parse([('X-Proxy-Auth', 'a'), ('x-proxy-auth', 'b')]),
        _refused(ProxyHeaderProblem.duplicateName, 'x-proxy-auth'),
      );
    });

    test('a value with a line break or non-ASCII text is refused', () {
      for (final value in ['a\r\nInjected: yes', 'a\tb', 'Grüße']) {
        expect(
          () => ProxyHeaders.parse([('X-Proxy-Auth', value)]),
          _refused(ProxyHeaderProblem.invalidValue),
        );
      }
    });
  });

  group('stored', () {
    test('round-trips through JSON', () {
      final headers = ProxyHeaders.parse([('X-Proxy-Auth', 'Basic abc')]);

      final loaded = ProxyHeaders.stored(headers.toJson());

      expect(loaded.headers, {'X-Proxy-Auth': 'Basic abc'});
    });

    test('missing is none', () {
      expect(ProxyHeaders.stored(null).isEmpty, isTrue);
    });

    test('anything unreadable is refused', () {
      expect(
        () => ProxyHeaders.stored('X-Proxy-Auth: a'),
        throwsA(isA<InvalidProxyHeaderError>()),
      );
      expect(
        () => ProxyHeaders.stored({'Authorization': 'Basic abc'}),
        throwsA(isA<InvalidProxyHeaderError>()),
      );
    });
  });

  test('never print a value', () {
    final headers = ProxyHeaders.parse([('X-Proxy-Auth', 'Basic secret')]);

    expect(headers.toString(), 'ProxyHeaders(X-Proxy-Auth)');
  });
}
