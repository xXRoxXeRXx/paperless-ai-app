import 'dart:io';

import 'instance_error.dart';

/// The validated base URL of an Instance: HTTPS, or plain HTTP to a local
/// host (see [isLocalHost]) once the user allowed it (ADR 0004).
///
/// Holding an [InstanceUrl] means the URL was checked, so the Instance
/// client cannot be pointed at plain HTTP on the internet.
final class InstanceUrl {
  const InstanceUrl._(this._uri);

  /// Parses user input. Adds `https://` when no scheme was typed, also
  /// when [allowLocalHttp] is on: plain HTTP must be typed out.
  ///
  /// `http://` is accepted only to a local host and only with
  /// [allowLocalHttp]; otherwise it throws [LocalHttpNotAllowedError] for a
  /// local host and [InsecureUrlError] for any other. Throws
  /// [InvalidUrlError] for anything else that is not a usable URL.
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
    if (scheme == 'http') {
      if (!isLocalHost(uri.host)) throw const InsecureUrlError();
      if (!allowLocalHttp) throw const LocalHttpNotAllowedError();
    }

    var path = uri.path;
    while (path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    return InstanceUrl._(uri.replace(scheme: scheme, path: path));
  }

  /// Reads the URL of a stored Account. Its local HTTP was allowed when it
  /// was signed in, so it is accepted here; HTTP to any other host is not.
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

/// Name suffixes that stay in a home network or VPN.
const _localSuffixes = ['.local', '.lan', '.home.arpa', '.internal'];

/// Whether [host] (as in [Uri.host]) is in the home network or a VPN:
/// a private, Tailscale (CGNAT), loopback or link-local IP address,
/// `localhost`, a name ending in `.local`, `.lan`, `.home.arpa` or
/// `.internal`, or a name without a dot (such as a Docker service name).
///
/// Only such a host may be reached over plain HTTP. A name that resolves
/// to a private address but looks public (`paperless.example.com`) does
/// not count: the check never resolves names.
bool isLocalHost(String host) {
  var name = host.toLowerCase();
  if (name.startsWith('[') && name.endsWith(']')) {
    name = name.substring(1, name.length - 1);
  }
  final address = InternetAddress.tryParse(name);
  if (address != null) return _isLocalAddress(address);

  while (name.endsWith('.')) {
    name = name.substring(0, name.length - 1);
  }
  if (name.isEmpty) return false;
  if (name == 'localhost' || name.endsWith('.localhost')) return true;
  if (!name.contains('.')) return true;
  return _localSuffixes.any(name.endsWith);
}

bool _isLocalAddress(InternetAddress address) {
  final b = address.rawAddress;
  if (address.type == InternetAddressType.IPv4) {
    return b[0] == 10 || // 10.0.0.0/8
        b[0] == 127 || // loopback
        (b[0] == 172 && b[1] >= 16 && b[1] <= 31) || // 172.16.0.0/12
        (b[0] == 192 && b[1] == 168) || // 192.168.0.0/16
        (b[0] == 169 && b[1] == 254) || // link-local
        (b[0] == 100 && b[1] >= 64 && b[1] <= 127); // 100.64.0.0/10
  }
  if (address.isLoopback) return true; // ::1
  return (b[0] & 0xfe) == 0xfc || // fc00::/7 unique local
      (b[0] == 0xfe && (b[1] & 0xc0) == 0x80); // fe80::/10 link-local
}
