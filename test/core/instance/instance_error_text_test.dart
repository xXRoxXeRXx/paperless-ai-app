import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_error_text.dart';
import 'package:paperless_ai/l10n/generated/app_localizations_de.dart';
import 'package:paperless_ai/l10n/generated/app_localizations_en.dart';

void main() {
  final en = AppLocalizationsEn();
  final de = AppLocalizationsDe();

  group('Client Certificate', () {
    test('every problem has its own text, in English and German', () {
      final texts = {
        for (final problem in ClientCertificateProblem.values)
          instanceErrorText(en, InvalidClientCertificateError(problem)),
      };
      final german = {
        for (final problem in ClientCertificateProblem.values)
          instanceErrorText(de, InvalidClientCertificateError(problem)),
      };

      expect(texts, hasLength(ClientCertificateProblem.values.length));
      expect(german, hasLength(ClientCertificateProblem.values.length));
      expect(
        instanceErrorText(
          en,
          const InvalidClientCertificateError(
            ClientCertificateProblem.wrongPassword,
          ),
        ),
        'The password does not open this certificate file.',
      );
    });

    test('a server asking for one points to the Client certificate', () {
      const error = ClientCertificateRequiredError();

      expect(instanceErrorText(en, error), contains('Client certificate'));
      expect(instanceErrorText(de, error), contains('Client-Zertifikat'));
    });
  });

  group('instanceErrorText for 5xx responses', () {
    for (final status in [502, 503, 504]) {
      test(
        'reports HTTP $status as temporarily unavailable in English and German',
        () {
          final error = InternalError(statusCode: status);

          expect(
            instanceErrorText(en, error),
            'The Instance or its connected archive is temporarily unavailable '
            '($status). Try again later.',
          );
          expect(
            instanceErrorText(de, error),
            'Die Instanz oder das angebundene Archiv ist vorübergehend nicht '
            'erreichbar ($status). Versuche es später erneut.',
          );
        },
      );
    }

    test('keeps HTTP 500 as an internal error in English and German', () {
      const error = InternalError(statusCode: 500);

      expect(
        instanceErrorText(en, error),
        'The Instance reported an internal error (500). Try again later.',
      );
      expect(
        instanceErrorText(de, error),
        'Die Instanz hat einen internen Fehler gemeldet (500). Versuche es '
        'später erneut.',
      );
    });
  });

  test('names the Paperless-ngx version the app needs, in English and '
      'German', () {
    const error = UnsupportedPaperlessNgxVersionError(minimum: '2.16.0');

    expect(
      instanceErrorText(en, error),
      'This Instance runs a Paperless-ngx version that is too old. The app '
      'needs Paperless-ngx 2.16.0 or newer.',
    );
    expect(
      instanceErrorText(de, error),
      'Diese Instanz läuft mit einer zu alten Paperless-ngx-Version. Die App '
      'benötigt Paperless-ngx 2.16.0 oder neuer.',
    );
  });

  test(
    'points to installing an own CA when the certificate is not trusted',
    () {
      expect(
        instanceErrorText(en, const CertificateError()),
        "The Instance's certificate is not trusted. Check that it is valid and "
        'issued for this address. If it comes from your own CA, install that '
        "CA's certificate on this device and restart the app.",
      );
      expect(
        instanceErrorText(de, const CertificateError()),
        'Das Zertifikat der Instanz ist nicht vertrauenswürdig. Prüfe, ob es '
        'gültig und für diese Adresse ausgestellt ist. Stammt es von einer '
        'eigenen CA, installiere deren Zertifikat auf diesem Gerät und starte '
        'die App neu.',
      );
    },
  );

  test('says plain http works only in the home network', () {
    expect(
      instanceErrorText(en, const InsecureUrlError()),
      'Plain http only works for addresses in your home network or VPN, '
      'because it would expose your credentials. Use https:// for this '
      'address.',
    );
    expect(
      instanceErrorText(de, const InsecureUrlError()),
      'Unverschlüsseltes http geht nur für Adressen im Heimnetz oder VPN, '
      'weil es deine Zugangsdaten preisgeben würde. Verwende für diese '
      'Adresse https://.',
    );
  });

  test('says single sign-on over plain http needs an IP address', () {
    expect(
      instanceErrorText(en, const SsoNeedsHttpsError()),
      "Single sign-on over unencrypted http only works with the Instance's "
      'IP address, because the browser could reach this name over the '
      'internet. Use https://, the IP address, or another way to sign in.',
    );
    expect(
      instanceErrorText(de, const SsoNeedsHttpsError()),
      'Single Sign-on über unverschlüsseltes http geht nur mit der '
      'IP-Adresse der Instanz, weil der Browser diesen Namen über das '
      'Internet erreichen könnte. Verwende https://, die IP-Adresse oder '
      'eine andere Anmeldung.',
    );
  });

  test('names the switch that allows local http', () {
    expect(
      instanceErrorText(en, const LocalHttpNotAllowedError()),
      'This address uses unencrypted http. To use it, turn on Allow local '
      'HTTP under Advanced sign-in options.',
    );
    expect(
      instanceErrorText(de, const LocalHttpNotAllowedError()),
      'Diese Adresse nutzt unverschlüsseltes http. Schalte dafür unter '
      'Erweiterte Anmeldeoptionen „Lokales HTTP erlauben“ ein.',
    );
  });

  group('Proxy Headers', () {
    test('a redirect points to the Proxy Headers, in English and German', () {
      const error = NotPaperlessAiError(redirected: true);

      expect(instanceErrorText(en, error), contains('Proxy headers'));
      expect(instanceErrorText(de, error), contains('Proxy-Header'));
      expect(
        instanceErrorText(en, const NotPaperlessAiError()),
        startsWith('This address does not look like Paperless-AI'),
      );
    });

    test('every problem names the header', () {
      for (final problem in ProxyHeaderProblem.values) {
        final error = InvalidProxyHeaderError(problem, 'X-Proxy-Auth');
        final text = instanceErrorText(en, error);
        final german = instanceErrorText(de, error);

        if (problem == ProxyHeaderProblem.incomplete) {
          expect(text, 'Each proxy header needs a name and a value.');
          expect(german, isNotEmpty);
        } else {
          expect(text, contains('X-Proxy-Auth'));
          expect(german, contains('X-Proxy-Auth'));
        }
      }
    });
  });
}
