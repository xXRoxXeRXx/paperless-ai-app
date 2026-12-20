import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/device_trust_store.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

/// Test-only certificates in test/support/tls: a CA ("Paperless-AI Test
/// CA", its key discarded) and a `localhost` server certificate it signed,
/// plus an unrelated CA in other-ca.der.
const _tls = 'test/support/tls';

Uint8List _caDer() => File('$_tls/ca.der').readAsBytesSync();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('derToPem', () {
    test(
      'writes the PEM block that openssl writes for the same certificate',
      () {
        final expected = File('$_tls/ca.pem')
            .readAsStringSync()
            .replaceAll('\r\n', '\n');

        expect(derToPem(_caDer()), expected);
      },
    );

    test('breaks the Base64 into lines of at most 64 characters', () {
      final pem = derToPem(Uint8List.fromList(List.filled(200, 7)));
      final body = pem.trim().split('\n');

      expect(body.first, '-----BEGIN CERTIFICATE-----');
      expect(body.last, '-----END CERTIFICATE-----');
      for (final line in body.sublist(1, body.length - 1)) {
        expect(line.length, lessThanOrEqualTo(64));
      }
      expect(
        base64Decode(body.sublist(1, body.length - 1).join()),
        List.filled(200, 7),
      );
    });
  });

  group('DeviceTrustStoreChannel', () {
    const channel = MethodChannel('paperless_ai/trust_store');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('asks Android for the user certificates', () async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return [_caDer()];
      });

      final certificates = await const DeviceTrustStoreChannel(
        platform: TargetPlatform.android,
      ).userCertificates();

      expect(calls, ['userCertificates']);
      expect(certificates, [_caDer()]);
    });

    test(
      'asks nothing on iOS, whose system trust has the user profiles',
      () async {
        var called = false;
        messenger.setMockMethodCallHandler(channel, (call) async {
          called = true;
          return [_caDer()];
        });

        final certificates = await const DeviceTrustStoreChannel(
          platform: TargetPlatform.iOS,
        ).userCertificates();

        expect(certificates, isEmpty);
        expect(called, isFalse);
      },
    );

    test('a failing trust store means no extra certificates', () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'TRUST_STORE');
      });

      final certificates = await const DeviceTrustStoreChannel(
        platform: TargetPlatform.android,
      ).userCertificates();

      expect(certificates, isEmpty);
    });

    test('a missing channel means no extra certificates', () async {
      final certificates = await const DeviceTrustStoreChannel(
        platform: TargetPlatform.android,
      ).userCertificates();

      expect(certificates, isEmpty);
    });
  });

  group('instanceHttpAdapters', () {
    test('is null without user certificates, so dio keeps its default', () {
      expect(instanceHttpAdapters(const [])(null, plainHttp: false), isNull);
    });

    test('skips a certificate it cannot read and reports it', () {
      final skipped = <Object>[];

      final adapters = instanceHttpAdapters([
        Uint8List.fromList([1, 2, 3]),
        _caDer(),
      ], onSkipped: skipped.add);

      expect(adapters(null, plainHttp: false), isNotNull);
      expect(skipped, hasLength(1));
    });

    test('makes a new adapter for every client', () {
      final adapters = instanceHttpAdapters([_caDer()]);

      expect(
        identical(
          adapters(null, plainHttp: false),
          adapters(null, plainHttp: false),
        ),
        isFalse,
      );
    });
  });

  group('an Instance behind an internal CA', () {
    late HttpServer server;
    late InstanceUrl url;
    HttpOverrides? bindingOverrides;

    setUp(() async {
      // The test binding answers every real HTTP request with 400; this
      // group talks to a real local TLS server.
      bindingOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      final context = SecurityContext()
        ..useCertificateChain('$_tls/server.pem')
        ..usePrivateKey('$_tls/server.key');
      server = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        0,
        context,
      );
      server.listen((request) {
        request.response
          ..headers.contentType = ContentType.json
          ..write('{"ok":true}')
          ..close();
      });
      url = InstanceUrl.parse('https://localhost:${server.port}');
    });

    tearDown(() async {
      await server.close(force: true);
      HttpOverrides.global = bindingOverrides;
    });

    test('is not trusted with the system CAs alone', () async {
      final client = InstanceClient(url: url, apiKey: 'key');

      await expectLater(
        client.getJson('/api/session'),
        throwsA(isA<CertificateError>()),
      );
    });

    test('is trusted once its CA is installed on the device', () async {
      final client = InstanceClient(
        url: url,
        apiKey: 'key',
        httpAdapter: instanceHttpAdapters([_caDer()])(null, plainHttp: false),
      );

      expect(await client.getJson('/api/session'), {'ok': true});
    });

    // #254: the connect flow closes its probe client; the next client
    // must still reach the Instance.
    test('a closed client does not cut off the next one', () async {
      final adapters = instanceHttpAdapters([_caDer()]);
      final probe = InstanceClient(
        url: url,
        apiKey: 'key',
        httpAdapter: adapters(null, plainHttp: false),
      );
      expect(await probe.getJson('/api/session'), {'ok': true});
      probe.close();

      final next = InstanceClient(
        url: url,
        apiKey: 'key',
        httpAdapter: adapters(null, plainHttp: false),
      );

      expect(await next.getJson('/api/session'), {'ok': true});
    });

    test('a different installed CA does not make it trusted', () async {
      final other = File('$_tls/other-ca.der').readAsBytesSync();
      final client = InstanceClient(
        url: url,
        apiKey: 'key',
        httpAdapter: instanceHttpAdapters([other])(null, plainHttp: false),
      );

      await expectLater(
        client.getJson('/api/session'),
        throwsA(isA<CertificateError>()),
      );
    });
  });
}
