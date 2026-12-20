import 'instance_error.dart';

/// The validated base URL of an Instance: HTTPS, or plain HTTP once the
/// user allowed it (ADR 0004).
///
/// Plain HTTP is never sent to the internet: the Instance transport
/// reaches a plain HTTP Instance only through `localNetworkHttpAdapter`,
/// which connects only to an address in the home network or a VPN (ADR
/// 0009). The name is not judged here.
final class InstanceUrl {
  const InstanceUrl._(this._uri);

  /// Parses user input. Adds `https://` when no scheme was typed, also
  /// when [allowLocalHttp] is on: plain HTTP must be typed out.
  ///
  /// `http://` is accepted only with [allowLocalHttp]; otherwise it throws
  /// [LocalHttpNotAllowedError]. Throws [InvalidUrlError] for anything
  /// else that is not a usable URL.
  factory InstanceUrl.parse(String input, {bool allowLocalHttp = false}) {
    var text = input.trim();
    if (text.isEmpty || text.contains(RegExp(r'\s'))) {
      throw const InvalidUrlError();
    }
    if (!text.contains('://')) text = 'https://$text';

    final uri = Uri.tryParse(text);
    if (uri == null) throw const InvalidUrlError();
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'https' && scheme != 'http' || uri.host.isEmpty) {
      throw const InvalidUrlError();
    }
    if (uri.hasQuery || uri.hasFragment || uri.userInfo.isNotEmpty) {
      throw const InvalidUrlError();
    }
    if (scheme == 'http' && !allowLocalHttp) {
      throw const LocalHttpNotAllowedError();
    }

    var path = uri.path;
    while (path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    return InstanceUrl._(uri.replace(scheme: scheme, path: path));
  }

  /// Reads the URL of a stored Account. Its local HTTP was allowed when it
  /// was signed in, so it is accepted here.
  factory InstanceUrl.stored(String url) =>
      InstanceUrl.parse(url, allowLocalHttp: true);

  final Uri _uri;

  /// The base URL as a [Uri].
  Uri get uri => _uri;

  /// Whether the Instance is reached over unencrypted HTTP.
  bool get isPlainHttp => _uri.scheme == 'http';

  /// Builds the full URL for an API [path] such as `/api/session`.
  Uri resolve(String path, [Map<String, String>? query]) => _uri.replace(
    path: '${_uri.path}$path',
    queryParameters: (query == null || query.isEmpty) ? null : query,
  );

  @override
  String toString() => _uri.toString();

  @override
  bool operator ==(Object other) => other is InstanceUrl && other._uri == _uri;

  @override
  int get hashCode => _uri.hashCode;
}
