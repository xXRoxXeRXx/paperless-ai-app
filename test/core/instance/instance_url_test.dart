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

  test('refuses plain http until local HTTP is allowed', () {
    for (final input in [
      'http://192.168.1.5:8000',
      'http://paperless.tail1234.ts.net',
      'http://paperless.example.com',
    ]) {
      expect(
        () => InstanceUrl.parse(input),
        throwsA(isA<LocalHttpNotAllowedError>()),
      );
    }
  });

  // ADR 0009: the name is not judged here. The transport connects only to
  // an address in the home network or a VPN, whatever the name.
  test('accepts plain http to any name once allowed (#288)', () {
    for (final host in [
      'paperless.tail1234.ts.net',
      'paperless.example.com',
      'nas.netbird.cloud',
    ]) {
      final url = InstanceUrl.parse('http://$host:8000', allowLocalHttp: true);

      expect(url.toString(), 'http://$host:8000');
      expect(url.isPlainHttp, isTrue);
    }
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

  test('a stored http URL is read back', () {
    expect(
      InstanceUrl.stored('http://paperless.lan:8000').toString(),
      'http://paperless.lan:8000',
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
