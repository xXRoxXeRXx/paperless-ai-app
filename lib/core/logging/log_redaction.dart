import 'dart:io';

/// Placeholder for a masked secret or query string.
const redactedPlaceholder = '<redacted>';

/// Placeholder for a masked file path.
const redactedPathPlaceholder = '<path>';

/// Masks sensitive data in a log text: API Keys, auth headers, Proxy
/// Header secrets, passwords, tickets, tokens, query strings, file paths and the source excerpt of a
/// [FormatException]. Applied by the app logger to every message and detail,
/// so exception texts can be logged without leaking secrets or Document file
/// names.
String redactLogText(String text) {
  var result = text;
  for (final rule in _rules) {
    result = result.replaceAllMapped(rule.pattern, rule.replace);
  }
  return result;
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

typedef _Rule = ({RegExp pattern, String Function(Match match) replace});

_Rule _rule(String pattern, String Function(Match match) replace) =>
    (pattern: RegExp(pattern, caseSensitive: false), replace: replace);

// A quoted value (which may hold spaces) or a bare one up to a delimiter.
const _value = r"""(?:"[^"\n]*"|'[^'\n]*'|[^\s"',;&})\]]+)""";

// Device directories a file path starts with. API paths such as
// `/api/documents` are kept: they help diagnose and carry no file names.
const _deviceRoots =
    'data|storage|sdcard|mnt|var|private|Users|home|tmp|Volumes|Library|'
    'System|Applications|cache|proc|dev|opt|usr|etc';

final List<_Rule> _rules = [
  // The source excerpt of a FormatException: with an offset, one source line
  // and a caret line; without one, the rest of the text (the source may span
  // lines).
  _rule(
    r'(FormatException(?::[^\n]*)?)\n(?:[^\n]*\n *\^[^\n]*|[\s\S]*)',
    (m) => '${m[1]}\n$redactedPlaceholder',
  ),
  // Query strings, which can carry tokens or search terms.
  _rule(r"""\?[^\s?#"'<>()]*=[^\s#"'<>()]*""", (_) => '?$redactedPlaceholder'),
  // Authorization headers (also Proxy-Authorization): the whole value,
  // whatever the scheme.
  _rule(
    r"""(["']?authorization["']?\s*[:=]\s*)(?:"[^"\n]*"|'[^'\n]*'|[^\n,;"'})\]]+)""",
    (m) => '${m[1]}$redactedPlaceholder',
  ),
  // Cookie and Set-Cookie headers: the whole value, which holds the session
  // and CSRF cookies, up to the end of the header; a list of them (as dio
  // prints headers) as a whole.
  _rule(
    r"""(["']?\b(?:set-)?cookie["']?\s*[:=]\s*)\[[^\]\n]*\]""",
    (m) => '${m[1]}[$redactedPlaceholder]',
  ),
  _rule(
    r"""(["']?\b(?:set-)?cookie["']?\s*[:=]\s*)(?:"[^"\n]*"|'[^'\n]*'|[^\s,"'})\[\]][^\n,"'})\[\]]*)""",
    (m) => '${m[1]}$redactedPlaceholder',
  ),
  _rule(
    r'\b(Bearer)\s+[A-Za-z0-9\-._~+/]+=*',
    (m) => '${m[1]} $redactedPlaceholder',
  ),
  // A Paperless-ngx token without its header: a long value with a digit,
  // so a sentence such as "Token refresh failed" is kept.
  _rule(
    r'\b(Token)\s+(?=[A-Za-z0-9\-._~+/]*\d)[A-Za-z0-9\-._~+/]{16,}=*',
    (m) => '${m[1]} $redactedPlaceholder',
  ),
  // Key-value secrets, in headers, JSON, maps and form fields, including
  // Proxy Headers such as CF-Access-Client-Secret or X-Proxy-Secret.
  _rule(
    r"""(["']?(?:x-api-key|api[_-]?key|password|passwd|ticket|\w*token|\w*secret|cf-access-client-id)["']?\s*[:=]\s*)"""
    '$_value',
    (m) => '${m[1]}$redactedPlaceholder',
  ),
  // File paths: FileSystemException's `path = '…'`, file URIs, Windows
  // drive paths and absolute paths in device directories. Line and column
  // numbers of stack frames are kept.
  _rule(
    r"""(path\s*=\s*)(?:'[^'\n]*'|"[^"\n]*")""",
    (m) => '${m[1]}$redactedPathPlaceholder',
  ),
  _rule(
    r"""file://[^\s'"()]*?(?=(?::\d+)*(?:[\s'"()]|$))""",
    (_) => redactedPathPlaceholder,
  ),
  _rule(
    r"""(?<![\w/\\])[a-z]:[\\/][^\s'"():;,]*""",
    (_) => redactedPathPlaceholder,
  ),
  _rule(
    r"""(?<![\w.~:/\\-])/(?:"""
    '$_deviceRoots'
    r""")\b(?:/[^\s'"():;,]*)?""",
    (_) => redactedPathPlaceholder,
  ),
];
