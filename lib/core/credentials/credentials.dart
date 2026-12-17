import '../instance/client_certificate.dart';
import '../instance/connection_settings.dart';
import '../instance/instance_type.dart';
import '../instance/instance_url.dart';
import '../instance/proxy_headers.dart';

export '../instance/client_certificate.dart' show ClientCertificate;
export '../instance/connection_settings.dart';
export '../instance/instance_type.dart';
export '../instance/proxy_headers.dart' show ProxyHeaders;

/// Where the API Key (or API Token) of an Account came from.
enum KeyOrigin {
  /// Issued to the app by a sign-in (password, two-factor, single
  /// sign-on): the app revokes it on sign-out and when it is replaced.
  issued,

  /// Pasted by the user, who may use it elsewhere too: the app only
  /// removes it from the device, never revokes it.
  pasted;

  /// [issued] for anything but `pasted`: before pasted Paperless-AI API
  /// Keys existed, every stored one came from a sign-in.
  static KeyOrigin fromName(Object? name) =>
      name == pasted.name ? pasted : issued;
}

/// What the app needs to talk to one Instance: its URL, its Instance Type,
/// the secret (an API Key on Paperless-AI, an API Token on Paperless-ngx)
/// and what a reverse proxy in front of it checks: Proxy Headers and a
/// Client Certificate.
class Credentials {
  const Credentials({
    required this.url,
    required this.apiKey,
    this.instanceType = InstanceType.paperlessAi,
    this.proxyHeaders = ProxyHeaders.none,
    this.clientCertificate,
    this.keyOrigin = KeyOrigin.issued,
  });

  /// The credentials for the Instance reached with [settings].
  Credentials.at(
    ConnectionSettings settings, {
    required String apiKey,
    InstanceType instanceType = InstanceType.paperlessAi,
    KeyOrigin keyOrigin = KeyOrigin.issued,
  }) : this(
         url: settings.url,
         apiKey: apiKey,
         instanceType: instanceType,
         proxyHeaders: settings.proxyHeaders,
         clientCertificate: settings.clientCertificate,
         keyOrigin: keyOrigin,
       );

  final InstanceUrl url;

  /// Secret: the API Key, or on a Paperless-ngx Instance the API Token.
  /// Only the Instance clients and the credential store read it.
  final String apiKey;

  final InstanceType instanceType;

  /// Secret values as well: only the Instance clients and the credential
  /// store read them.
  final ProxyHeaders proxyHeaders;

  /// Presented in every TLS handshake with the Instance; null when the
  /// Account has none. Its file and password are secret as well.
  final ClientCertificate? clientCertificate;

  final KeyOrigin keyOrigin;

  /// How the app reaches the Instance of these credentials.
  ConnectionSettings get connectionSettings => ConnectionSettings(
    url,
    proxyHeaders: proxyHeaders,
    clientCertificate: clientCertificate,
  );

  /// Whether signing out or replacing these credentials revokes the API
  /// Key on the Instance: only a Paperless-AI API Key the app was issued.
  /// A pasted key belongs to the user, and Paperless-ngx has no endpoint
  /// to revoke an API Token.
  bool get revocable =>
      instanceType == InstanceType.paperlessAi && keyOrigin == KeyOrigin.issued;

  /// Never prints the API Key, a Proxy Header's value or the Client
  /// Certificate's file or password.
  @override
  String toString() =>
      'Credentials($url, ${instanceType.name}, ${keyOrigin.name} apiKey: '
      '<redacted>, $proxyHeaders'
      '${clientCertificate == null ? '' : ', $clientCertificate'})';
}
