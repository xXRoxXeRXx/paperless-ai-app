import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'instance_error.dart';

/// The largest Client Certificate file the app takes. A PKCS#12 file with
/// a certificate chain and its key is a few KiB; the limit keeps an
/// accidental pick of a large file out of the device's secure storage.
const maxClientCertificateBytes = 256 * 1024;

/// The Client Certificate of an Account: a PKCS#12 file (`.p12` / `.pfx`)
/// with a certificate and its private key, which the app presents in every
/// TLS handshake with its Instance, for a server in front of it that lets
/// only known clients through (mutual TLS, ADR 0007).
///
/// Holding a [ClientCertificate] means it was checked: the password opens
/// the file, and it holds a certificate with a private key that fits it.
/// The file and the password are secrets, like the API Key: [toString]
/// names the [subject] only.
final class ClientCertificate {
  const ClientCertificate._({
    required this._pkcs12,
    required this._password,
    required this.subject,
    required this.expires,
  });

  /// Checks the PKCS#12 file [pkcs12] with [password] and reads the
  /// [subject] and expiry of its certificate. Sends nothing anywhere: the
  /// certificate is read in a TLS handshake with the app itself, on the
  /// device's loopback address.
  ///
  /// Throws [InvalidClientCertificateError] when the password does not
  /// open the file, it holds no private key, or it is no PKCS#12 file the
  /// app can read. A file larger than [maxClientCertificateBytes] is
  /// refused unread.
  static Future<ClientCertificate> read(
    Uint8List pkcs12,
    String password,
  ) async {
    if (pkcs12.length > maxClientCertificateBytes) {
      throw const InvalidClientCertificateError(
        ClientCertificateProblem.unreadable,
      );
    }
    final serverContext = SecurityContext(withTrustedRoots: false);
    _present(serverContext, pkcs12, password);
    final certificate = await _certificateShownBy(serverContext);
    if (certificate == null) {
      throw const InvalidClientCertificateError(
        ClientCertificateProblem.unreadable,
      );
    }
    return ClientCertificate._(
      pkcs12: Uint8List.fromList(pkcs12),
      password: password,
      subject: subjectText(certificate.subject),
      expires: certificate.endValidity.toUtc(),
    );
  }

  /// Reads the Client Certificate of a stored Account: null when [json]
  /// is null. Throws [InvalidClientCertificateError] when it is not what
  /// [toJson] wrote.
  static ClientCertificate? stored(Object? json) {
    if (json == null) return null;
    if (json case {
      'pkcs12': final String pkcs12,
      'password': final String password,
      'subject': final String subject,
      'expires': final String expires,
    }) {
      final bytes = _tryBase64(pkcs12);
      final expiry = DateTime.tryParse(expires);
      if (bytes != null && bytes.isNotEmpty && expiry != null) {
        return ClientCertificate._(
          pkcs12: bytes,
          password: password,
          subject: subject,
          expires: expiry.toUtc(),
        );
      }
    }
    throw const InvalidClientCertificateError(
      ClientCertificateProblem.unreadable,
    );
  }

  final Uint8List _pkcs12;
  final String _password;

  /// Who the certificate names, for example `CN=Phone, O=Example`.
  final String subject;

  /// When the certificate stops being valid, in UTC.
  final DateTime expires;

  /// Whether the certificate is no longer valid at [now].
  bool isExpiredAt(DateTime now) => !now.isBefore(expires);

  /// Makes [context] present this certificate and its key in a TLS
  /// handshake. Throws [InvalidClientCertificateError] when they cannot be
  /// read any more.
  void presentIn(SecurityContext context) =>
      _present(context, _pkcs12, _password);

  /// For the credential store only: it carries the file and the password.
  Map<String, String> toJson() => {
    'pkcs12': base64Encode(_pkcs12),
    'password': _password,
    'subject': subject,
    'expires': expires.toIso8601String(),
  };

  /// Never prints the file or the password.
  @override
  String toString() => 'ClientCertificate($subject)';

  /// [subject] as Dart's TLS names it, `/CN=Phone/O=Example`, written the
  /// way people read it: `CN=Phone, O=Example`.
  static String subjectText(String subject) => subject
      .split(RegExp(r'/(?=[A-Za-z][A-Za-z0-9.]*=)'))
      .where((part) => part.isNotEmpty)
      .join(', ');

  static void _present(
    SecurityContext context,
    Uint8List pkcs12,
    String password,
  ) {
    // PKCS#12 is DER: an ASN.1 SEQUENCE. Dart's TLS would take PEM too,
    // but the app keeps to the one format it asks for.
    if (pkcs12.isEmpty || pkcs12.first != 0x30) {
      throw const InvalidClientCertificateError(
        ClientCertificateProblem.unreadable,
      );
    }
    try {
      context.useCertificateChainBytes(pkcs12, password: password);
    } on TlsException catch (e) {
      final wrongPassword = '${e.osError?.message}'.contains(
        'INCORRECT_PASSWORD',
      );
      throw InvalidClientCertificateError(
        wrongPassword
            ? ClientCertificateProblem.wrongPassword
            : ClientCertificateProblem.unreadable,
      );
    }
    try {
      context.usePrivateKeyBytes(pkcs12, password: password);
    } on TlsException {
      throw const InvalidClientCertificateError(
        ClientCertificateProblem.unreadable,
      );
    } on ArgumentError {
      // Dart's TLS: "Expected private key, but none was found".
      throw const InvalidClientCertificateError(
        ClientCertificateProblem.noPrivateKey,
      );
    }
  }

  /// The certificate a TLS server with [serverContext] shows, read by letting
  /// it serve one handshake on the loopback address. Null when the
  /// handshake fails, such as for a key that does not fit the certificate.
  static Future<X509Certificate?> _certificateShownBy(
    SecurityContext serverContext,
  ) async {
    final server = await SecureServerSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
      serverContext,
    );
    final connections = server.listen(
      (socket) => socket.destroy(),
      onError: (Object _) {},
    );
    X509Certificate? shown;
    try {
      final socket = await SecureSocket.connect(
        InternetAddress.loopbackIPv4,
        server.port,
        // Trusts nothing, so every certificate comes through here.
        context: SecurityContext(withTrustedRoots: false),
        onBadCertificate: (certificate) {
          shown = certificate;
          return true;
        },
        timeout: const Duration(seconds: 5),
      );
      shown ??= socket.peerCertificate;
      socket.destroy();
    } on IOException {
      return null;
    } finally {
      await connections.cancel();
      await server.close();
    }
    return shown;
  }

  static Uint8List? _tryBase64(String text) {
    try {
      return base64Decode(text);
    } on FormatException {
      return null;
    }
  }
}
