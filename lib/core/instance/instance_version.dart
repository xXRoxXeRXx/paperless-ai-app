/// Oldest Paperless-AI version the app supports: personal API Keys with
/// scopes, Libraries and the Built-in Archive first appear in 4.5.0.
const minimumInstanceVersion = '4.5.0';

/// Whether [version] (for example `4.5.2` or `4.6.0-beta.1`) is at least
/// [minimumInstanceVersion]. Unparseable versions are not supported.
bool isSupportedVersion(String version) {
  final found = _parse(version);
  if (found == null) return false;
  final minimum = _parse(minimumInstanceVersion)!;
  for (var i = 0; i < 3; i++) {
    if (found[i] != minimum[i]) return found[i] > minimum[i];
  }
  return true;
}

List<int>? _parse(String version) {
  final match = RegExp(r'^v?(\d+)\.(\d+)(?:\.(\d+))?')
      .firstMatch(version.trim());
  if (match == null) return null;
  return [
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3) ?? '0'),
  ];
}
