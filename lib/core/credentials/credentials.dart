import '../instance/instance_type.dart';
import '../instance/instance_url.dart';
import '../instance/proxy_headers.dart';

export '../instance/instance_type.dart';
export '../instance/proxy_headers.dart' show ProxyHeaders;

/// What the app needs to talk to one Instance: its URL, its Instance Type,
/// the secret (an API Key on Paperless-AI, an API Token on Paperless-ngx)
/// and the Proxy Headers a reverse proxy in front of it checks.
class Credentials {
  const Credentials({
    required this.url,
    required this.apiKey,
    this.instanceType = InstanceType.paperlessAi,
    this.proxyHeaders = ProxyHeaders.none,
  });

  final InstanceUrl url;

  /// Secret: the API Key, or on a Paperless-ngx Instance the API Token.
  /// Only the Instance clients and the credential store read it.
  final String apiKey;

  final InstanceType instanceType;

  /// Secret values as well: only the Instance clients and the credential
  /// store read them.
  final ProxyHeaders proxyHeaders;

  /// Never prints the API Key or a Proxy Header's value.
  @override
  String toString() =>
      'Credentials($url, ${instanceType.name}, apiKey: <redacted>, '
      '$proxyHeaders)';
}
