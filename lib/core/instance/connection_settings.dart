import 'client_certificate.dart';
import 'instance_url.dart';
import 'proxy_headers.dart';

/// How the app reaches one Instance, before and after sign-in: its URL and
/// what a reverse proxy in front of it checks, the Proxy Headers (ADR 0005)
/// and the Client Certificate (ADR 0007).
///
/// The Proxy Header values and the Client Certificate are secrets: only
/// the Instance clients and the credential store read them. [toString]
/// prints neither.
final class ConnectionSettings {
  const ConnectionSettings(
    this.url, {
    this.proxyHeaders = ProxyHeaders.none,
    this.clientCertificate,
  });

  final InstanceUrl url;

  /// Sent with every request to the Instance. Secret values.
  final ProxyHeaders proxyHeaders;

  /// Presented in every TLS handshake with the Instance; null when there
  /// is none. Secret.
  final ClientCertificate? clientCertificate;

  /// Names the Proxy Headers and the certificate's subject only.
  @override
  String toString() =>
      'ConnectionSettings($url, $proxyHeaders'
      '${clientCertificate == null ? '' : ', $clientCertificate'})';
}
