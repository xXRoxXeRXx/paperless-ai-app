import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

void main() {
  test('accepts an https URL and drops a trailing slash', () {
    final url = InstanceUrl.parse(' https://paperless.example.com/ ');

    expect(url.toString(), 'https://paperless.example.com');
  });

  test('keeps a sub path behind a reverse proxy', () {
    final url = InstanceUrl.parse('https://example.com/paperless-ai/');

    expect(url.toString(), 'https://example.com/paperless-ai');
  });

  test('assumes https when the user leaves out the scheme', () {
    expect(
      InstanceUrl.parse('paperless.example.com:8443').toString(),
      'https://paperless.example.com:8443',
    );
  });

  test('refuses plain http', () {
    expect(
      () => InstanceUrl.parse('http://paperless.example.com'),
      throwsA(isA<InsecureUrlError>()),
    );
  });

  for (final input in [
    '',
    '   ',
    'https://',
    'ftp://example.com',
    'https://exa mple.com',
  ]) {
    test('refuses invalid input "$input"', () {
      expect(() => InstanceUrl.parse(input), throwsA(isA<InvalidUrlError>()));
    });
  }

  test('resolves API paths against the base URL', () {
    final url = InstanceUrl.parse('https://example.com/paperless-ai');

    expect(
      url.resolve('/api/session').toString(),
      'https://example.com/paperless-ai/api/session',
    );
  });
}
