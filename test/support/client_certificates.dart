import 'dart:io';
import 'dart:typed_data';

import 'package:paperless_ai/core/instance/client_certificate.dart';

/// The test-only TLS files; see test/support/tls/README.md.
const tlsFixtures = 'test/support/tls';

/// The password of every PKCS#12 file in [tlsFixtures].
const testCertificatePassword = 'test';

/// The subject of `client.p12`, as the app shows it.
const testCertificateSubject = 'CN=Test Device, O=Paperless-AI Tests';

/// The bytes of the PKCS#12 file [name] in [tlsFixtures].
Uint8List pkcs12Fixture([String name = 'client.p12']) =>
    File('$tlsFixtures/$name').readAsBytesSync();

/// `client.p12` (or [name]) read as a Client Certificate. Opens a
/// loopback TLS server: in a widget test, call it inside
/// `tester.runAsync`.
Future<ClientCertificate> testClientCertificate([String name = 'client.p12']) =>
    ClientCertificate.read(pkcs12Fixture(name), testCertificatePassword);
