import 'instance_error.dart';

/// The validated base URL of an Instance. Always HTTPS.
///
/// Holding an [InstanceUrl] means the URL was checked, so the Instance
/// client cannot be pointed at plain HTTP.
final class InstanceUrl {
  const InstanceUrl._(this._uri);

  /// Parses user input. Adds `https://` when no scheme was typed.
  ///
  /// Throws [InsecureUrlError] for `http://` and [InvalidUrlError] for
  /// anything else that is not a usable HTTPS URL.
  factory InstanceUrl.parse(String input) {
    var text = input.trim();
    if (text.isEmpty || text.contains(RegExp(r'\s'))) {
      throw const InvalidUrlError();
    }
    if (!text.contains('://')) text = 'https://$text';

    final uri = Uri.tryParse(text);
    if (uri == null) throw const InvalidUrlError();
    if (uri.scheme.toLowerCase() == 'http') throw const InsecureUrlError();
    if (uri.scheme.toLowerCase() != 'https' || uri.host.isEmpty) {
      throw const InvalidUrlError();
    }
    if (uri.hasQuery || uri.hasFragment || uri.userInfo.isNotEmpty) {
      throw const InvalidUrlError();
    }

    var path = uri.path;
    while (path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    return InstanceUrl._(uri.replace(path: path));
  }

  final Uri _uri;

  /// The base URL as a [Uri].
  Uri get uri => _uri;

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
