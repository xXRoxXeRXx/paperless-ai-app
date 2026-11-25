import '../instance/instance_url.dart';

/// What the app needs to talk to one Instance: its URL and the API Key.
class Credentials {
  const Credentials({required this.url, required this.apiKey});

  final InstanceUrl url;

  /// Secret. Only the Instance client and the credential store read it.
  final String apiKey;

  /// Never prints the API Key.
  @override
  String toString() => 'Credentials($url, apiKey: <redacted>)';
}
