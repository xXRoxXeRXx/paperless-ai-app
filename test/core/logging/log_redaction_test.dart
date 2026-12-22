import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/logging/log_redaction.dart';

void main() {
  group('redactLogText', () {
    final cases = <String, (String, String, String)>{
      'x-api-key header': (
        'x-api-key: abc123secret',
        'abc123secret',
        'x-api-key: <redacted>',
      ),
      'api key in JSON': (
        '{"apiKey": "abc123secret"}',
        'abc123secret',
        '{"apiKey": <redacted>}',
      ),
      'Authorization header': (
        'Authorization: Token abc123secret',
        'abc123secret',
        'Authorization: <redacted>',
      ),
      'Bearer token': (
        'sent Bearer eyJhbGciOi.payload.sig= upstream',
        'eyJhbGciOi',
        'sent Bearer <redacted> upstream',
      ),
      'password with spaces': (
        "{'password': 'my secret pw'}",
        'my secret pw',
        "{'password': <redacted>}",
      ),
      'password form field': (
        'password=hunter2&remember=1',
        'hunter2',
        'password=<redacted>&remember=1',
      ),
      'ticket': ('ticket: t-42-abc', 't-42-abc', 'ticket: <redacted>'),
      'token': ('refresh_token=r3fr3sh', 'r3fr3sh', 'refresh_token=<redacted>'),
      'Cloudflare Access secret header': (
        'CF-Access-Client-Secret: 3f9a.c0ffee',
        '3f9a.c0ffee',
        'CF-Access-Client-Secret: <redacted>',
      ),
      'Cloudflare Access id header': (
        'CF-Access-Client-Id: 1a2b3c.access',
        '1a2b3c.access',
        'CF-Access-Client-Id: <redacted>',
      ),
      'Proxy Headers in a map': (
        '{CF-Access-Client-Id: 1a2b3c.access, '
            'CF-Access-Client-Secret: 3f9a.c0ffee, accept: json}',
        'c0ffee',
        '{CF-Access-Client-Id: <redacted>, '
            'CF-Access-Client-Secret: <redacted>, accept: json}',
      ),
      'Proxy-Authorization header': (
        'Proxy-Authorization: Basic dXNlcjpwYXNz',
        'dXNlcjpwYXNz',
        'Proxy-Authorization: <redacted>',
      ),
      'Cookie header': (
        'Cookie: sessionid=s3ss10n; csrftoken=c5rf',
        's3ss10n',
        'Cookie: <redacted>',
      ),
      'Set-Cookie header': (
        'Set-Cookie: sessionid=s3ss10n; Path=/; HttpOnly; Secure',
        's3ss10n',
        'Set-Cookie: <redacted>',
      ),
      'cookie in a header map': (
        '{cookie: sessionid=s3ss10n; csrftoken=c5rf, accept: json}',
        's3ss10n',
        '{cookie: <redacted>, accept: json}',
      ),
      'set-cookie list in a header map': (
        '{set-cookie: [sessionid=s3ss10n; Path=/, csrftoken=c5rf], '
            'vary: Cookie}',
        'c5rf',
        '{set-cookie: [<redacted>], vary: Cookie}',
      ),
      'secret header in JSON': (
        '{"X-Proxy-Secret": "s3cr3t value"}',
        's3cr3t',
        '{"X-Proxy-Secret": <redacted>}',
      ),
      'client secret form field': (
        'client_secret=abc123&grant_type=x',
        'abc123',
        'client_secret=<redacted>&grant_type=x',
      ),
      'bare Paperless-ngx token': (
        'sent Token 0123456789abcdef0123456789abcdef01234567 upstream',
        '0123456789abcdef',
        'sent Token <redacted> upstream',
      ),
      'query string': (
        'GET https://paperless.example/api/search?q=Tax%20Invoice&page=2 '
            'failed',
        'Tax',
        'GET https://paperless.example/api/search?<redacted> failed',
      ),
      'FileSystemException path': (
        "FileSystemException: Cannot open file, path = '/data/user/0/app/"
            "cache/My Invoice.pdf' (OS Error: No such file, errno = 2)",
        'Invoice',
        'FileSystemException: Cannot open file, path = <path> '
            '(OS Error: No such file, errno = 2)',
      ),
      'unquoted device path': (
        'cannot read /storage/emulated/0/Download/Invoice.pdf now',
        'Invoice',
        'cannot read <path> now',
      ),
      'file URI keeps line and column': (
        '#0 main (file:///Users/me/app/lib/main.dart:12:3)',
        'Users/me',
        '#0 main (<path>:12:3)',
      ),
      'Windows path': (
        r'failed at C:\Users\me\Documents\Invoice.pdf',
        'Invoice',
        'failed at <path>',
      ),
      'FormatException with an offset': (
        'FormatException: Unexpected character (at character 3)\n'
            '{"name": "Secret Invoice"}\n'
            '  ^\n',
        'Secret Invoice',
        'FormatException: Unexpected character (at character 3)\n'
            '<redacted>\n',
      ),
      'FormatException without an offset': (
        'FormatException: Invalid date format\nSecret\nInvoice',
        'Secret',
        'FormatException: Invalid date format\n<redacted>',
      ),
    };

    for (final MapEntry(key: name, value: (input, secret, expected))
        in cases.entries) {
      test('masks $name', () {
        final redacted = redactLogText(input);
        expect(redacted, isNot(contains(secret)));
        expect(redacted, expected);
      });
    }

    test('masks a quoted secret up to its real end', () {
      for (final key in ['password', 'token', 'Authorization', 'Cookie']) {
        for (final (text, expected) in [
          ('{"$key": "ab\\"cdefgh", "a": 1}', '{"$key": <redacted>, "a": 1}'),
          ("{'$key': 'ab\\'cdefgh', 'a': 1}", "{'$key': <redacted>, 'a': 1}"),
          ('$key: "ab cdefgh\\" next', '$key: <redacted> next'),
          ('$key: "ab cdefgh', '$key: <redacted>'),
          (
            r'{\"KEY\":\"ab\\\"cdefgh\",\"a\":1}'.replaceFirst('KEY', key),
            r'{\"KEY\":<redacted>,\"a\":1}'.replaceFirst('KEY', key),
          ),
        ]) {
          expect(redactLogText(text), expected, reason: text);
        }
      }
    });

    test('masks a truncated list of cookies', () {
      expect(redactLogText('set-cookie: [a=bcd'), 'set-cookie: [<redacted>');
    });

    test('stays fast on long runs of quotes and backslashes', () {
      final watch = Stopwatch()..start();
      for (final run in [r'\', r'\"', '"', ' ', 'a']) {
        redactLogText('password: "${run * 5000}');
        redactLogText('password: \\"${run * 5000}');
      }
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    });

    test('keeps API paths and plain diagnostics', () {
      const text = 'GET /api/documents/12 failed (TimeoutError)';
      expect(redactLogText(text), text);
      expect(
        redactLogText('package:paperless_ai/main.dart 12:3  main'),
        'package:paperless_ai/main.dart 12:3  main',
      );
    });

    test('keeps words that only name a secret or a token', () {
      for (final text in [
        'the secret of a good scan',
        'Token refresh failed (TimeoutError)',
        'Proxy Headers: 2 configured',
      ]) {
        expect(redactLogText(text), text);
      }
    });
  });

  group('describeErrorForLog', () {
    test('gives the type and OS error code without the path', () {
      const error = FileSystemException(
        'Cannot open file',
        '/data/user/0/app/cache/Invoice.pdf',
        OSError('No such file', 2),
      );
      expect(describeErrorForLog(error), 'FileSystemException (OS error 2)');
    });

    test('gives only the type of other errors', () {
      expect(describeErrorForLog(StateError('secret')), 'StateError');
    });
  });
}
