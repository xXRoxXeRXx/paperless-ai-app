import '../../../../core/instance/paperless_ngx_client.dart';
import '../../../documents/data/paperless_ngx/paperless_ngx_documents_json.dart';
import '../metadata_repository.dart';

/// [MetadataRepository] of a Paperless-ngx Instance, through
/// [PaperlessNgxClient]. Reads only: the Capabilities offer no metadata
/// management on Paperless-ngx yet, so changes throw [UnsupportedError].
class PaperlessNgxMetadataRepository implements MetadataRepository {
  const PaperlessNgxMetadataRepository(this._client);

  final PaperlessNgxClient _client;

  /// The list path of [kind].
  static String _path(MetadataKind kind) => switch (kind) {
    MetadataKind.tags => '/api/tags/',
    MetadataKind.correspondents => '/api/correspondents/',
    MetadataKind.documentTypes => '/api/document_types/',
  };

  /// Every page of the list of [kind].
  @override
  Future<List<MetadataItem>> fetch(MetadataKind kind) => _client.getAllPages(
    _path(kind),
    parseItem: parsePaperlessNgxMetadataItem,
  );

  @override
  Future<MetadataItem> create(
    MetadataKind kind, {
    required String name,
    int? libraryId,
    String? colorHex,
  }) => throw UnsupportedError('Managing metadata on Paperless-ngx');

  @override
  Future<void> update(
    MetadataKind kind,
    int id, {
    required String name,
    String? colorHex,
    bool clearColor = false,
  }) => throw UnsupportedError('Managing metadata on Paperless-ngx');

  @override
  Future<void> delete(MetadataKind kind, int id) =>
      throw UnsupportedError('Managing metadata on Paperless-ngx');
}
