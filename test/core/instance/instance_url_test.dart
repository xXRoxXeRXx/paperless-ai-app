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

  test('refuses plain http to a public host, even with local HTTP allowed', () {
    for (final allow in [false, true]) {
      expect(
        () => InstanceUrl.parse(
          'http://paperless.example.com',
          allowLocalHttp: allow,
        ),
        throwsA(isA<InsecureUrlError>()),
      );
    }
  });

  test('refuses plain http to a local host until local HTTP is allowed', () {
    expect(
      () => InstanceUrl.parse('http://192.168.1.5:8000'),
      throwsA(isA<LocalHttpNotAllowedError>()),
    );
  });

  test('accepts plain http to a local host once allowed', () {
    final url = InstanceUrl.parse(
      'HTTP://192.168.1.5:8000/paperless/',
      allowLocalHttp: true,
    );

    expect(url.toString(), 'http://192.168.1.5:8000/paperless');
    expect(url.isPlainHttp, isTrue);
    expect(
      url.resolve('/api/session').toString(),
      'http://192.168.1.5:8000/paperless/api/session',
    );
  });

  test('still assumes https without a scheme when local HTTP is allowed', () {
    final url = InstanceUrl.parse('192.168.1.5:8000', allowLocalHttp: true);

    expect(url.toString(), 'https://192.168.1.5:8000');
    expect(url.isPlainHttp, isFalse);
  });

  test('a stored local http URL is read back, a public one is not', () {
    expect(
      InstanceUrl.stored('http://paperless.lan:8000').toString(),
      'http://paperless.lan:8000',
    );
    expect(
      () => InstanceUrl.stored('http://paperless.example.com'),
      throwsA(isA<InsecureUrlError>()),
    );
  });

  group('isLocalHost', () {
    for (final host in [
      '10.0.0.2',
      '172.16.0.1',
      '172.31.255.254',
      '192.168.178.20',
      '100.64.0.1',
      '100.127.255.254',
      '127.0.0.1',
      '169.254.10.1',
      '::1',
      '[::1]',
      'fd12:3456::1',
      'fe80::1',
      'localhost',
      'paperless.localhost',
      'paperless',
      'NAS.local',
      'paperless.lan',
      'paperless.home.arpa',
      'paperless.corp.internal',
      'paperless.lan.',
    ]) {
      test('"$host" is local', () => expect(isLocalHost(host), isTrue));
    }

    for (final host in [
      '8.8.8.8',
      '172.15.0.1',
      '172.32.0.1',
      '100.63.255.255',
      '100.128.0.1',
      '192.169.0.1',
      '2001:db8::1',
      'paperless.example.com',
      'lan.example.com',
      'localhost.example.com',
      'example.local.com',
    ]) {
      test('"$host" is not local', () => expect(isLocalHost(host), isFalse));
    }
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
