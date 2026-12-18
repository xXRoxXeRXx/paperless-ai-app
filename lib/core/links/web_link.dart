/// Parses [href] as a web link: `http` or `https` with a host. Null for
/// anything else, such as `intent:`, `file:` or another app's scheme, so a
/// link from a Document or an answer can only open a web page.
Uri? parseWebLink(String? href) {
  if (href == null || href.isEmpty) return null;
  final uri = Uri.tryParse(href.trim());
  return uri != null && isWebLink(uri) ? uri : null;
}

/// Whether [uri] is a web link: `http` or `https` with a host.
bool isWebLink(Uri uri) {
  final scheme = uri.scheme.toLowerCase();
  return (scheme == 'http' || scheme == 'https') &&
      uri.hasAuthority &&
      uri.host.isNotEmpty;
}
