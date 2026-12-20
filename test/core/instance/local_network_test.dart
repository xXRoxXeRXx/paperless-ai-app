import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/device_trust_store.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/local_network.dart';

void main() {
  group('isLocalAddress', () {
    for (final address in [
      '10.0.0.2',
      '172.16.0.1',
      '172.31.255.254',
      '192.168.178.20',
      '100.64.0.1',
      '100.101.102.103',
      '100.127.255.254',
      '127.0.0.1',
      '169.254.10.1',
      '::1',
      'fd12:3456::1',
      'fd7a:115c:a1e0::1',
      'fe80::1',
      '::ffff:192.168.1.5',
    ]) {
      test('$address is local', () {
        expect(isLocalAddress(InternetAddress(address)), isTrue);
      });
    }

    for (final address in [
      '8.8.8.8',
      '172.15.0.1',
      '172.32.0.1',
      '100.63.255.255',
      '100.128.0.1',
      '192.169.0.1',
      '203.0.113.7',
      '2001:db8::1',
      '::ffff:8.8.8.8',
    ]) {
      test('$address is not local', () {
        expect(isLocalAddress(InternetAddress(address)), isFalse);
      });
    }
  });

  group('a plain HTTP Instance', () {
    late HttpServer server;
    late List<String?> hosts;
    HttpOverrides? bindingOverrides;

    setUp(() async {
      // The test binding answers every real HTTP request with 400; this
      // group talks to a real local server.
      bindingOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      hosts = [];
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) {
        hosts.add(request.headers.host);
        request.response
          ..headers.contentType = ContentType.json
          ..write('{"ok":true}')
          ..close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
      HttpOverrides.global = bindingOverrides;
    });

    InstanceClient client(String host, List<String> addresses) =>
        InstanceClient(
          url: InstanceUrl.parse(
            'http://$host:${server.port}',
            allowLocalHttp: true,
          ),
          apiKey: 'key',
          httpAdapter: localNetworkHttpAdapter(
            lookup: (name) async {
              expect(name, host);
              return [for (final a in addresses) InternetAddress(a)];
            },
          ),
          timeout: const Duration(seconds: 5),
        );

    // #288: a Tailscale MagicDNS name, or any name of a VPN or home
    // network, works when it resolves into the home network or a VPN.
    test('is reached by a name that resolves to a local address', () async {
      final instance = client('nas.tail1234.ts.net', ['127.0.0.1']);

      expect(await instance.getJson('/api/session'), {'ok': true});
      expect(hosts, ['nas.tail1234.ts.net']);
      instance.close();
    });

    test(
      'is not reached by a name that resolves to a public address',
      () async {
        final instance = client('paperless.example.com', ['203.0.113.7']);

        await expectLater(
          instance.getJson('/api/session'),
          throwsA(isA<InsecureUrlError>()),
        );
        expect(hosts, isEmpty);
        instance.close();
      },
    );

    test('is reached only over the local address of a mixed name', () async {
      final instance = client('nas.example.com', ['203.0.113.7', '127.0.0.1']);

      expect(await instance.getJson('/api/session'), {'ok': true});
      instance.close();
    });

    // A home LAN address that cannot be reached while away must not use up
    // the connection timeout before the VPN address is tried.
    test(
      'is reached over a later address when the first never answers',
      () async {
        final instance = InstanceClient(
          url: InstanceUrl.parse(
            'http://nas.example.com:${server.port}',
            allowLocalHttp: true,
          ),
          apiKey: 'key',
          httpAdapter: localNetworkHttpAdapter(
            lookup: (_) async => [
              InternetAddress('10.255.255.1'),
              InternetAddress('127.0.0.1'),
            ],
          ),
          timeout: const Duration(seconds: 2),
        );

        expect(await instance.getJson('/api/session'), {'ok': true});
        instance.close();
      },
    );

    test('gets the local network check without an adapter', () async {
      final local = InstanceClient(
        url: InstanceUrl.parse(
          'http://127.0.0.1:${server.port}',
          allowLocalHttp: true,
        ),
        apiKey: 'key',
      );
      final public = InstanceClient(
        url: InstanceUrl.parse('http://203.0.113.7', allowLocalHttp: true),
        apiKey: 'key',
      );

      expect(await local.getJson('/api/session'), {'ok': true});
      await expectLater(
        public.getJson('/api/session'),
        throwsA(isA<InsecureUrlError>()),
      );
      local.close();
      public.close();
    });

    test('gets the local network check from the adapter factory', () async {
      final adapters = instanceHttpAdapters(const []);
      final public = InstanceClient(
        url: InstanceUrl.parse('http://203.0.113.7', allowLocalHttp: true),
        apiKey: 'key',
        httpAdapter: adapters(null, plainHttp: true),
      );

      await expectLater(
        public.getJson('/api/session'),
        throwsA(isA<InsecureUrlError>()),
      );
      public.close();
    });
  });
}
