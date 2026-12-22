import 'dart:convert';
import 'dart:io';

/// Placeholder for a masked secret or query string.
const redactedPlaceholder = '<redacted>';

/// Placeholder for a masked file path.
const redactedPathPlaceholder = '<path>';

// A shorter secret, such as `1`, would also mask unrelated log text.
const _minStandaloneLength = 8;

// A short ordinary word, such as `documents`, is also part of API paths and
// package names, so it is not masked on its own either. A longer one is more
// likely a passphrase.
final _plainWord = RegExp(r'^[A-Za-z]?[a-z]{1,10}$');

// The values registered for each Proxy Header, by its lower-case name.
final _proxyHeaderValues = <String, Set<String>>{};

// One rule per Proxy Header name, masking whatever follows it.
final _proxyHeaderNameRules = <String, _Rule>{};

// One rule per secret that is masked wherever it appears.
final _proxyHeaderSecretRules = <String, _Rule>{};

/// Makes [redactLogText] mask the values of these Proxy Headers from now on,
/// whatever their names are. `ProxyHeaders` calls it for every header it
/// accepts, in each isolate that reads them.
///
/// Anything that follows one of the header names is masked. The value, the
/// credentials after its auth scheme (`Basic …`) and their single parts are
/// also masked without the name, unless they are too short or too ordinary
/// a word to tell from other log text.
void registerProxyHeadersForRedaction(Map<String, String> headers) {
  for (final MapEntry(key: name, :value) in headers.entries) {
    final key = name.toLowerCase();
    final values = _proxyHeaderValues.putIfAbsent(key, () => {});
    if (!values.add(value)) continue;
    final known = _longestFirst(values.expand(_writtenForms));
    const rest = r"""[^\n,;"'})\]]*""";
    _proxyHeaderNameRules[key] = _rule(
      '((?<![\\w-])${RegExp.escape(name)}$_separator\\[?)'
      '(?:(?:$known)$rest|$_quoted|$rest)',
    );
    for (final secret in _secretsIn(value)) {
      if (secret.length < _minStandaloneLength || _plainWord.hasMatch(secret)) {
        continue;
      }
      _proxyHeaderSecretRules[secret] ??= _rule(
        _longestFirst(_writtenForms(secret)),
      );
    }
  }
}

// The value itself, everything after its auth scheme, and each part of it,
// such as the parameters of a Digest value. Each also without the name before
// a `=` or `:`, which leaves the password of `user:password`.
Set<String> _secretsIn(String value) => {
  for (final text in [
    value,
    value.substring(value.indexOf(' ') + 1),
    ...value.split(RegExp(r'[\s,;]+')),
  ]) ...{
    text,
    for (final separator in ['=', ':'])
      text
          .substring(text.indexOf(separator) + 1)
          .replaceAll(RegExp(r'^"|"$'), ''),
  },
};

// How a log text may write [secret]: as it is, escaped in JSON (also in JSON
// held by a JSON string), or percent-encoded in a URL or form.
Set<String> _writtenForms(String secret) {
  final json = _jsonEscaped(secret);
  return {
    secret,
    json,
    _jsonEscaped(json),
    Uri.encodeFull(secret),
    Uri.encodeComponent(secret),
    Uri.encodeQueryComponent(secret),
  };
}

String _jsonEscaped(String text) {
  final json = jsonEncode(text);
  return json.substring(1, json.length - 1);
}

// A pattern for any of [texts], with any white space for a space. The longest
// comes first, so a text is not cut short by another one it starts with.
String _longestFirst(Iterable<String> texts) =>
    (texts.toList()..sort((a, b) => b.length.compareTo(a.length)))
        .map((text) => RegExp.escape(text).replaceAll(RegExp(' +'), r'\s+'))
        .join('|');

/// Masks sensitive data in a log text: API Keys, auth headers, the values of
/// the user's Proxy Headers, passwords, tickets, tokens, query strings, file
/// paths and the source excerpt of a [FormatException]. Applied by the app
/// logger to every message and detail, so exception texts can be logged
/// without leaking secrets or Document file names.
///
/// Every rule sees the original text, so what one rule masks never hides a
/// secret from another; overlapping matches are masked as one.
String redactLogText(String text) {
  final masks = [
    for (final rule
        in _rules
            .followedBy(_proxyHeaderNameRules.values)
            .followedBy(_proxyHeaderSecretRules.values))
      for (final match in rule.pattern.allMatches(text))
        (
          start: match.start + (match.groupCount > 0 ? match[1]!.length : 0),
          end: match.end,
          placeholder: rule.placeholder,
        ),
  ]..removeWhere((mask) => mask.start == mask.end);
  masks.sort((a, b) {
    final byStart = a.start.compareTo(b.start);
    return byStart != 0 ? byStart : b.end.compareTo(a.end);
  });

  final result = StringBuffer();
  var end = 0;
  for (final mask in masks) {
    if (mask.start >= end) {
      result
        ..write(text.substring(end, mask.start))
        ..write(mask.placeholder);
    }
    if (mask.end > end) end = mask.end;
  }
  result.write(text.substring(end));
  return result.toString();
}

/// A short, path-free summary of [error] for a log entry: its type, plus the
/// OS error code of a [FileSystemException], which (unlike its text) never
/// carries a file path.
String describeErrorForLog(Object error) {
  final code = error is FileSystemException ? error.osError?.errorCode : null;
  return code == null
      ? '${error.runtimeType}'
      : '${error.runtimeType} (OS error $code)';
}

// Masks each match of [pattern] except its first group, if it has one, which
// must stand at the start of the match.
typedef _Rule = ({RegExp pattern, String placeholder});

_Rule _rule(String pattern, [String placeholder = redactedPlaceholder]) =>
    (pattern: RegExp(pattern, caseSensitive: false), placeholder: placeholder);

// What stands between a key and its value, with the closing quote of the key,
// which is escaped in JSON held by a JSON string.
const _separator = r"""\\*["']?\s*[:=]\s*""";

// A quoted value, which may hold spaces and escaped quotes: in JSON held by a
// JSON string, in JSON or a map, or ending in a plain backslash. Without a
// closing quote (a truncated text) it is the rest of the line.
const _quoted =
    r"""(?:\\"(?:[^"\\\n]|\\\\(?:\\.|[^\\\n]))*\\"|"""
    r""""(?:[^"\\\n]|\\.)*"|'(?:[^'\\\n]|\\.)*'|"""
    r""""[^"\n]*"|'[^'\n]*'|\\*["'][^\n]*)""";

// A quoted value or a bare one up to a delimiter.
const _value =
    '(?:$_quoted|'
    r"""[^\s"',;&})\]]+)""";

// Device directories a file path starts with. API paths such as
// `/api/documents` are kept: they help diagnose and carry no file names.
const _deviceRoots =
    'data|storage|sdcard|mnt|var|private|Users|home|tmp|Volumes|Library|'
    'System|Applications|cache|proc|dev|opt|usr|etc';

final List<_Rule> _rules = [
  // The source excerpt of a FormatException: with an offset, one source line
  // and a caret line; without one, the rest of the text (the source may span
  // lines).
  _rule(r'(FormatException(?::[^\n]*)?\n)(?:[^\n]*\n *\^[^\n]*|[\s\S]*)'),
  // Query strings, which can carry tokens or search terms.
  _rule(r"""(\?)[^\s?#"'<>()]*=[^\s#"'<>()]*"""),
  // Authorization headers (also Proxy-Authorization): the whole value,
  // whatever the scheme.
  _rule(
    '(authorization$_separator)(?:$_quoted|'
    r"""[^\n,;"'})\]]+)""",
  ),
  // Cookie and Set-Cookie headers: the whole value, which holds the session
  // and CSRF cookies, up to the end of the header; a list of them (as dio
  // prints headers) as a whole.
  _rule('(\\b(?:set-)?cookie$_separator\\[)[^\\]\\n]*'),
  _rule(
    '(\\b(?:set-)?cookie$_separator)(?:$_quoted|'
    r"""[^\s,"'})\[\]][^\n,"'})\[\]]*)""",
  ),
  _rule(r'\b(Bearer\s+)[A-Za-z0-9\-._~+/]+=*'),
  // A Paperless-ngx token without its header: a long value with a digit,
  // so a sentence such as "Token refresh failed" is kept.
  _rule(r'\b(Token\s+)(?=[A-Za-z0-9\-._~+/]*\d)[A-Za-z0-9\-._~+/]{16,}=*'),
  // Key-value secrets, in headers, JSON, maps and form fields, including
  // Proxy Headers such as CF-Access-Client-Secret or X-Proxy-Secret.
  _rule(
    r'((?:x-api-key|api[_-]?key|password|passwd|ticket|\w*token|\w*secret|cf-access-client-id)'
    '$_separator)$_value',
  ),
  // File paths: FileSystemException's `path = '…'`, file URIs, Windows
  // drive paths and absolute paths in device directories. Line and column
  // numbers of stack frames are kept.
  _rule(r"""(path\s*=\s*)(?:'[^'\n]*'|"[^"\n]*")""", redactedPathPlaceholder),
  _rule(
    r"""file://[^\s'"()]*?(?=(?::\d+)*(?:[\s'"()]|$))""",
    redactedPathPlaceholder,
  ),
  _rule(r"""(?<![\w/\\])[a-z]:[\\/][^\s'"():;,]*""", redactedPathPlaceholder),
  _rule(
    r"""(?<![\w.~:/\\-])/(?:"""
    '$_deviceRoots'
    r""")\b(?:/[^\s'"():;,]*)?""",
    redactedPathPlaceholder,
  ),
];
