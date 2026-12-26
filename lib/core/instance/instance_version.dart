/// Oldest Paperless-AI version the app supports: native app sign-in
/// (`POST /api/auth/token`, `DELETE /api/auth/token`) first appears in 4.8.0.
const minimumInstanceVersion = '4.8.0';

/// Oldest Paperless-AI version that supports bulk ZIP download
/// (`GET /api/documents/download`).
const bulkDownloadMinimumVersion = '4.8.1';

/// Paperless-AI release whose `POST /api/documents/bulk` takes
/// `edit.storagePath`.
const bulkStoragePathMinimumVersion = '4.11.0';

/// Oldest Paperless-AI version that tells which files it already holds
/// (`POST /api/documents/lookup`).
const fileLookupMinimumVersion = '4.9.1';

/// Oldest Paperless-AI version that supports Document Notes
/// (`GET /api/documents/:id/notes`).
const notesMinimumVersion = '4.8.1';

/// Oldest Paperless-AI version that turns, removes and reorders the pages
/// of a Document (`POST /api/documents/:id/pages`).
const pageEditMinimumVersion = '4.8.2';

/// Oldest Paperless-ngx release that turns single pages, removes and
/// reorders them (`edit_pdf`); 2.16 and 2.17 only turn all pages at once.
const paperlessNgxPageEditMinimumVersion = '2.18.0';

/// The first Paperless-ngx release that keeps the versions of a Document's
/// file (`POST /api/documents/<id>/update_version/`).
const paperlessNgxVersionsMinimumVersion = '3.0.0';

/// Paperless-ngx release from which notes need the Document permissions,
/// too, not only the ones for notes.
const paperlessNgxNotesNeedDocumentPermissionsVersion = '3.0.0';

/// Paperless-ngx release from which edited pages are stored as a new version
/// of the Document; older ones replace the original file for good.
const paperlessNgxPageEditKeepsOriginalVersion = '3.0.0';

/// Whether [version] (for example `4.8.0` or `4.9.0-beta.1`) is at least
/// [minimumInstanceVersion]. Unparseable versions are not supported.
bool isSupportedVersion(String version) =>
    isVersionAtLeast(version, minimumInstanceVersion);

/// Whether [version] is at least [minimum]. Unparseable versions return false.
bool isVersionAtLeast(String version, String minimum) {
  final found = _parse(version);
  final min = _parse(minimum);
  if (found == null || min == null) return false;
  for (var i = 0; i < 3; i++) {
    if (found[i] != min[i]) return found[i] > min[i];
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
