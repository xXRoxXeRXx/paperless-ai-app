import '../logging/log_redaction.dart';
import 'instance_error.dart';

/// The Proxy Headers of an Account: request headers the app sends with
/// every request to its Instance, for a reverse proxy in front of it that
/// checks its own credentials, such as Authelia or Cloudflare Access
/// (ADR 0005).
///
/// Holding [ProxyHeaders] means they were checked: every name is a valid
/// header name the Instance clients do not set themselves, and every value
/// is one line of visible text. Their values are secrets, like the API Key:
/// [toString] names the headers only, and the log redaction masks them.
final class ProxyHeaders {
  const ProxyHeaders._(this._headers);

  /// No Proxy Headers.
  static const none = ProxyHeaders._({});

  /// Headers the Instance clients or the HTTP stack set themselves, so a
  /// Proxy Header may not replace them. Lower case.
  static const reservedNames = {
    'authorization',
    'x-api-key',
    'accept',
    'accept-encoding',
    'content-type',
    'content-length',
    'host',
    'connection',
    'transfer-encoding',
    'te',
    'upgrade',
    'expect',
  };

  static final _token = RegExp(r"^[!#$%&'*+\-.^_`|~0-9A-Za-z]+$");
  static final _visibleText = RegExp(r'^[\x20-\x7E]+$');

  /// Checks what the user typed, one `(name, value)` pair per row. Both
  /// are trimmed; a row left empty on both sides is skipped.
  ///
  /// Throws [InvalidProxyHeaderError] naming the first row that is
  /// incomplete, not a valid header, reserved, or a repeated name.
  factory ProxyHeaders.parse(Iterable<(String, String)> rows) {
    final headers = <String, String>{};
    final seen = <String>{};
    for (final (rawName, rawValue) in rows) {
      final name = rawName.trim();
      final value = rawValue.trim();
      if (name.isEmpty && value.isEmpty) continue;
      if (name.isEmpty || value.isEmpty) {
        throw InvalidProxyHeaderError(ProxyHeaderProblem.incomplete, name);
      }
      if (!_token.hasMatch(name)) {
        throw InvalidProxyHeaderError(ProxyHeaderProblem.invalidName, name);
      }
      final lower = name.toLowerCase();
      if (reservedNames.contains(lower)) {
        throw InvalidProxyHeaderError(ProxyHeaderProblem.reservedName, name);
      }
      if (!seen.add(lower)) {
        throw InvalidProxyHeaderError(ProxyHeaderProblem.duplicateName, name);
      }
      if (!_visibleText.hasMatch(value)) {
        throw InvalidProxyHeaderError(ProxyHeaderProblem.invalidValue, name);
      }
      headers[name] = value;
    }
    registerProxyHeadersForRedaction(headers);
    return headers.isEmpty ? none : ProxyHeaders._(Map.unmodifiable(headers));
  }

  /// Reads the Proxy Headers of a stored Account: [none] when [json] is
  /// null. Throws [InvalidProxyHeaderError] for anything that would not
  /// pass [ProxyHeaders.parse].
  factory ProxyHeaders.stored(Object? json) {
    if (json == null) return none;
    if (json is! Map) {
      throw const InvalidProxyHeaderError(ProxyHeaderProblem.invalidName, '');
    }
    return ProxyHeaders.parse([
      for (final MapEntry(:key, :value) in json.entries)
        (key is String ? key : '', value is String ? value : ''),
    ]);
  }

  final Map<String, String> _headers;

  /// Each header name with its value, in the order they were entered.
  Map<String, String> get headers => _headers;

  /// The header names, in the order they were entered.
  Iterable<String> get names => _headers.keys;

  bool get isEmpty => _headers.isEmpty;

  bool get isNotEmpty => _headers.isNotEmpty;

  /// For the credential store only: it carries the values.
  Map<String, String> toJson() => _headers;

  /// Never prints a value.
  @override
  String toString() => 'ProxyHeaders(${names.join(', ')})';
}
