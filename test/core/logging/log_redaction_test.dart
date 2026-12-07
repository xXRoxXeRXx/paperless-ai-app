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

    test('keeps API paths and plain diagnostics', () {
      const text = 'GET /api/documents/12 failed (TimeoutError)';
      expect(redactLogText(text), text);
      expect(
        redactLogText('package:paperless_ai/main.dart 12:3  main'),
        'package:paperless_ai/main.dart 12:3  main',
      );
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
