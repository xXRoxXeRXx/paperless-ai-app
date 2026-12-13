import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/proxy_headers.dart';

Matcher _refused(ProxyHeaderProblem problem, [String name = 'X-Proxy-Auth']) =>
    throwsA(
      isA<InvalidProxyHeaderError>()
          .having((e) => e.problem, 'problem', problem)
          .having((e) => e.name, 'name', name),
    );

void main() {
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
