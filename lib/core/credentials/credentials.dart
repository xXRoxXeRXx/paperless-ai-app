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
  Credentials({
    required InstanceUrl url,
    required this.apiKey,
    this.instanceType = InstanceType.paperlessAi,
    ProxyHeaders proxyHeaders = ProxyHeaders.none,
    ClientCertificate? clientCertificate,
    this.keyOrigin = KeyOrigin.issued,
  }) : connectionSettings = ConnectionSettings(
         url,
         proxyHeaders: proxyHeaders,
         clientCertificate: clientCertificate,
       );

  /// The credentials for the Instance reached with [connectionSettings].
  const Credentials.at(
    this.connectionSettings, {
    required this.apiKey,
    this.instanceType = InstanceType.paperlessAi,
    this.keyOrigin = KeyOrigin.issued,
  });

  /// How the app reaches the Instance: its URL, Proxy Headers and Client
  /// Certificate. The last two are secret: only the Instance clients and
  /// the credential store read them.
  final ConnectionSettings connectionSettings;

  /// Secret: the API Key, or on a Paperless-ngx Instance the API Token.
  /// Only the Instance clients and the credential store read it.
  final String apiKey;

  final InstanceType instanceType;

  final KeyOrigin keyOrigin;

  InstanceUrl get url => connectionSettings.url;

  /// Secret values as well: only the Instance clients and the credential
  /// store read them.
  ProxyHeaders get proxyHeaders => connectionSettings.proxyHeaders;

  /// Presented in every TLS handshake with the Instance; null when the
  /// Account has none. Its file and password are secret as well.
  ClientCertificate? get clientCertificate =>
      connectionSettings.clientCertificate;

  /// Whether signing out or replacing these credentials revokes the API
  /// Key on the Instance: only a Paperless-AI API Key the app was issued.
  /// A pasted key belongs to the user, and Paperless-ngx has no endpoint
  /// to revoke an API Token.
  bool get revocable =>
      instanceType == InstanceType.paperlessAi && keyOrigin == KeyOrigin.issued;

  /// Whether signing out leaves a pasted Paperless-AI API Key valid on the
  /// Instance, where the user can revoke it. False for every Paperless-ngx
  /// API Token, although the app never revokes those either.
  bool get keepsPastedKey =>
      instanceType == InstanceType.paperlessAi && keyOrigin == KeyOrigin.pasted;

  /// Never prints the API Key, a Proxy Header's value or the Client
  /// Certificate's file or password.
  @override
  String toString() =>
      'Credentials($url, ${instanceType.name}, ${keyOrigin.name} apiKey: '
      '<redacted>, $proxyHeaders'
      '${clientCertificate == null ? '' : ', $clientCertificate'})';
}
