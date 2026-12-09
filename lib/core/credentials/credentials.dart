import '../instance/instance_type.dart';
import '../instance/instance_url.dart';

export '../instance/instance_type.dart';

/// What the app needs to talk to one Instance: its URL, its Instance Type
/// and the secret (an API Key on Paperless-AI, an API Token on
/// Paperless-ngx).
class Credentials {
  const Credentials({
    required this.url,
    required this.apiKey,
    this.instanceType = InstanceType.paperlessAi,
  });

  final InstanceUrl url;

  /// Secret: the API Key, or on a Paperless-ngx Instance the API Token.
  /// Only the Instance clients and the credential store read it.
  final String apiKey;

  final InstanceType instanceType;

  /// Never prints the API Key.
  @override
  String toString() =>
      'Credentials($url, ${instanceType.name}, apiKey: <redacted>)';
}
