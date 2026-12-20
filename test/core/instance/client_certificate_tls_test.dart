import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/client_certificate.dart';
import 'package:paperless_ai/core/instance/device_trust_store.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

import '../../support/client_certificates.dart';

/// A local HTTPS server that lets only clients with a certificate issued
/// by the test client CA through (mutual TLS), as nginx, Caddy or Traefik
/// do with client authentication on. Answers every request with JSON.
Future<SecureServerSocket> _mutualTlsServer() async {
  final context = SecurityContext(withTrustedRoots: false)
    ..useCertificateChain('$tlsFixtures/server.pem')
    ..usePrivateKey('$tlsFixtures/server.key')
    ..setTrustedCertificates('$tlsFixtures/client-ca.pem');
  final server = await SecureServerSocket.bind(
    InternetAddress.loopbackIPv4,
    0,
    context,
    requireClientCertificate: true,
  );
  server.listen(
    (socket) {
      final subject = socket.peerCertificate?.subject ?? '';
      final body = jsonEncode({'client': subject});
      socket.listen((_) {
        socket
          ..write(
            'HTTP/1.1 200 OK\r\n'
            'Content-Type: application/json\r\n'
            'Content-Length: ${utf8.encode(body).length}\r\n'
            'Connection: close\r\n\r\n'
            '$body',
          )
          ..close();
      }, onError: (Object _) {});
    },
    // A client without an accepted certificate fails the handshake here.
    onError: (Object _) {},
  );
  return server;
}

void main() {
  late SecureServerSocket server;
  late InstanceUrl url;
  final ca = File('$tlsFixtures/ca.der').readAsBytesSync();

  setUp(() async {
    server = await _mutualTlsServer();
    url = InstanceUrl.parse('https://localhost:${server.port}');
  });

  tearDown(() => server.close());

  InstanceClient client(ClientCertificate? certificate) => InstanceClient(
    url: url,
    apiKey: 'key',
    httpAdapter: instanceHttpAdapters([ca])(certificate, plainHttp: false),
    timeout: const Duration(seconds: 5),
  );

  // These tests assert only an InstanceError: Dart's SecureServerSocket
  // closes a refused connection without sending a TLS alert, so the client
  // sees "Connection closed before full header was received" (an
  // UnreachableError). Servers that send the alert, such as OpenSSL's on
  // TLS 1.2 and 1.3, give a ClientCertificateRequiredError; that mapping
  // is covered in instance_response_parser_test.dart.
  test('the handshake fails without a client certificate', () async {
    final noCertificate = client(null);
    addTearDown(noCertificate.close);

    await expectLater(
      noCertificate.getJson('/api/session'),
      throwsA(isA<InstanceError>()),
    );
  });

  test('the handshake succeeds with the client certificate, which the '
      'server sees', () async {
    final withCertificate = client(await testClientCertificate());
    addTearDown(withCertificate.close);

    expect(await withCertificate.getJson('/api/session'), {
      'client': '/CN=Test Device/O=Paperless-AI Tests',
    });
  });

  test('a certificate the server does not trust gets no further', () async {
    final untrusted = client(await testClientCertificate('other-client.p12'));
    addTearDown(untrusted.close);

    await expectLater(
      untrusted.getJson('/api/session'),
      throwsA(isA<InstanceError>()),
    );
  });

  test('each client with the certificate owns its adapter (#254)', () async {
    final certificate = await testClientCertificate();
    final first = client(certificate);
    expect(await first.getJson('/api/session'), isNotNull);
    first.close();

    final next = client(certificate);
    addTearDown(next.close);

    expect(await next.getJson('/api/session'), isNotNull);
  });
}
