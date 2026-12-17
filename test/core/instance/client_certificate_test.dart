import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/client_certificate.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';

import '../../support/client_certificates.dart';

Matcher _invalid(ClientCertificateProblem problem) => throwsA(
  isA<InvalidClientCertificateError>().having(
    (e) => e.problem,
    'problem',
    problem,
  ),
);

void main() {
  group('read', () {
    test('accepts a PKCS#12 file with the right password and reads its '
        'subject and expiry', () async {
      final certificate = await testClientCertificate();

      expect(certificate.subject, testCertificateSubject);
      expect(certificate.expires.isUtc, isTrue);
      // Issued for 100 years in December 2026.
      expect(certificate.expires.year, greaterThanOrEqualTo(2126));
      expect(certificate.isExpiredAt(DateTime.utc(2026, 12, 17)), isFalse);
      expect(certificate.isExpiredAt(certificate.expires), isTrue);
    });

    test('refuses a wrong password', () async {
      await expectLater(
        ClientCertificate.read(pkcs12Fixture(), 'wrong'),
        _invalid(ClientCertificateProblem.wrongPassword),
      );
    });

    test('refuses a file without a private key', () async {
      await expectLater(
        ClientCertificate.read(
          pkcs12Fixture('client-nokey.p12'),
          testCertificatePassword,
        ),
        _invalid(ClientCertificateProblem.noPrivateKey),
      );
    });

    test('refuses a file that is no PKCS#12 file', () async {
      final pem = File('$tlsFixtures/client-ca.pem').readAsBytesSync();

      await expectLater(
        ClientCertificate.read(pem, testCertificatePassword),
        _invalid(ClientCertificateProblem.unreadable),
      );
      await expectLater(
        ClientCertificate.read(Uint8List(0), ''),
        _invalid(ClientCertificateProblem.unreadable),
      );
    });

    test('refuses a file far too large for a certificate unread', () async {
      // Starts like DER, so only the size can refuse it.
      final large = Uint8List(maxClientCertificateBytes + 1)..[0] = 0x30;

      await expectLater(
        ClientCertificate.read(large, testCertificatePassword),
        _invalid(ClientCertificateProblem.unreadable),
      );
    });
  });

  group('storage', () {
    test('survives saving and loading', () async {
      final certificate = await testClientCertificate();

      final loaded = ClientCertificate.stored(certificate.toJson())!;

      expect(loaded.subject, certificate.subject);
      expect(loaded.expires, certificate.expires);
      expect(loaded.toJson(), certificate.toJson());
    });

    test('nothing stored is no certificate', () {
      expect(ClientCertificate.stored(null), isNull);
    });

    test('refuses what it did not write', () {
      for (final json in [
        'text',
        {'pkcs12': 'AAAA'},
        {
          'pkcs12': 'not base64!',
          'password': 'p',
          'subject': 'CN=x',
          'expires': '2030-01-01T00:00:00.000Z',
        },
        {
          'pkcs12': 'AAAA',
          'password': 'p',
          'subject': 'CN=x',
          'expires': 'someday',
        },
      ]) {
        expect(
          () => ClientCertificate.stored(json),
          throwsA(isA<InvalidClientCertificateError>()),
          reason: '$json',
        );
      }
    });
  });

  test('never prints the file or the password', () async {
    final certificate = await testClientCertificate();
    final json = certificate.toJson();

    expect(certificate.toString(), contains('Test Device'));
    expect(certificate.toString(), isNot(contains(json['pkcs12']!)));
    expect(certificate.toString(), isNot(contains(testCertificatePassword)));
  });

  test('a TLS context presents it', () async {
    final certificate = await testClientCertificate();

    expect(
      () => certificate.presentIn(SecurityContext(withTrustedRoots: false)),
      returnsNormally,
    );
  });

  test('writes the subject the way people read it', () {
    expect(
      ClientCertificate.subjectText('/CN=Phone/O=Example Inc./C=DE'),
      'CN=Phone, O=Example Inc., C=DE',
    );
    expect(ClientCertificate.subjectText('/CN=a/b'), 'CN=a/b');
  });
}
