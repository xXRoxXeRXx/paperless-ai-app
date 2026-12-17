import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

import '../../support/client_certificates.dart';

void main() {
  final url = InstanceUrl.parse('https://paperless.example');

  group('ConnectionSettings', () {
    test('has no Proxy Headers and no Client Certificate unless given', () {
      final settings = ConnectionSettings(url);

      expect(settings.url, url);
      expect(settings.proxyHeaders.isEmpty, isTrue);
      expect(settings.clientCertificate, isNull);
      expect(settings.toString(), 'ConnectionSettings($url, ProxyHeaders())');
    });

    test('never prints a Proxy Header value or the Client Certificate file '
        'or password', () async {
      final certificate = await testClientCertificate();
      final settings = ConnectionSettings(
        url,
        proxyHeaders: ProxyHeaders.parse([('X-Proxy-Auth', 'Basic abc')]),
        clientCertificate: certificate,
      );
      final text = settings.toString();

      expect(text, contains('$url'));
      expect(text, contains('X-Proxy-Auth'));
      expect(text, contains('Test Device'));
      expect(text, isNot(contains('Basic abc')));
      expect(text, isNot(contains(certificate.toJson()['pkcs12']!)));
      expect(text, isNot(contains(testCertificatePassword)));
    });
  });

  group('Credentials and ConnectionSettings', () {
    test('credentials made from settings carry all of them', () async {
      final certificate = await testClientCertificate();
      final headers = ProxyHeaders.parse([('X-Proxy-Auth', 'Basic abc')]);
      final credentials = Credentials.at(
        ConnectionSettings(
          url,
          proxyHeaders: headers,
          clientCertificate: certificate,
        ),
        apiKey: 'token',
        instanceType: InstanceType.paperlessNgx,
        keyOrigin: KeyOrigin.pasted,
      );

      expect(credentials.url, url);
      expect(credentials.apiKey, 'token');
      expect(credentials.instanceType, InstanceType.paperlessNgx);
      expect(credentials.keyOrigin, KeyOrigin.pasted);
      expect(credentials.proxyHeaders, same(headers));
      expect(credentials.clientCertificate, same(certificate));
    });

    test('credentials made from settings default to an issued '
        'Paperless-AI API Key', () {
      final credentials = Credentials.at(
        ConnectionSettings(url),
        apiKey: 'key',
      );

      expect(credentials.instanceType, InstanceType.paperlessAi);
      expect(credentials.keyOrigin, KeyOrigin.issued);
      expect(credentials.revocable, isTrue);
    });

    test('credentials keep the settings they were made from', () {
      final settings = ConnectionSettings(url);

      expect(
        Credentials.at(settings, apiKey: 'key').connectionSettings,
        same(settings),
      );
    });

    test('the settings of credentials are the ones they were made with', () {
      final headers = ProxyHeaders.parse([('X-Proxy-Auth', 'Basic abc')]);
      final settings = Credentials(
        url: url,
        apiKey: 'key',
        proxyHeaders: headers,
      ).connectionSettings;

      expect(settings.url, url);
      expect(settings.proxyHeaders, same(headers));
      expect(settings.clientCertificate, isNull);
    });
  });
}
