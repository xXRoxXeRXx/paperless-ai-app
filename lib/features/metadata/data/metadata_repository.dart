import 'dart:ui' show Color;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/instance_client.dart';
import '../../../core/instance/instance_error.dart';
import '../../documents/data/document_metadata.dart';

export '../../documents/data/document_metadata.dart' show MetadataItem;

/// Which taxonomy collection is being viewed or edited.
enum MetadataKind {
  tags('tags', hasColor: true),
  correspondents('correspondents'),
  documentTypes('document-types');

  const MetadataKind(this.apiPath, {this.hasColor = false});

  /// Path segment under `/api/`.
  final String apiPath;

  /// Whether entries of this kind carry an optional colour (tags only).
  final bool hasColor;
}

/// Formats [color] as a lowercase `#rrggbb` hex string for the Instance API.
String colorToHex(Color color) {
  final r = (color.r * 255).round().clamp(0, 255);
  final g = (color.g * 255).round().clamp(0, 255);
  final b = (color.b * 255).round().clamp(0, 255);
  String hex(int c) => c.toRadixString(16).padLeft(2, '0');
  return '#${hex(r)}${hex(g)}${hex(b)}';
}

/// Reads, creates, updates and deletes tags, correspondents and document types
/// through [InstanceClient].
class MetadataRepository {
  const MetadataRepository(this._client);

  final InstanceClient _client;

  /// `GET /api/{kind}`: all entries the key may read, across every readable
  /// Library.
  Future<List<MetadataItem>> fetch(MetadataKind kind) async {
    final json = await _client.getJson('/api/${kind.apiPath}');
    if (json is! List) throw const NotPaperlessAiError();
    return [for (final item in json) ?MetadataItem.tryParse(item)];
  }

  /// `POST /api/{kind}`: creates a new tag, correspondent or document type.
  Future<MetadataItem> create(
    MetadataKind kind, {
    required String name,
    int? libraryId,
    String? colorHex,
  }) async {
    final json = await _client.postJson('/api/${kind.apiPath}', {
      'name': name.trim(),
      'libraryId': ?libraryId,
      if (kind.hasColor && colorHex != null) 'color': colorHex,
    });
    final item = MetadataItem.tryParse(json);
    if (item == null) throw const NotPaperlessAiError();
    return item;
  }

  /// `PATCH /api/{kind}/{id}`: updates the name (and for tags, colour) of an
  /// existing entry.
  Future<void> update(
    MetadataKind kind,
    int id, {
    required String name,
    String? colorHex,
    bool clearColor = false,
  }) async {
    await _client.patchJson('/api/${kind.apiPath}/$id', {
      'name': name.trim(),
      if (kind.hasColor && (colorHex != null || clearColor))
        'color': clearColor ? null : colorHex,
    });
  }

  /// `DELETE /api/{kind}/{id}`: deletes an entry on the Instance.
  Future<void> delete(MetadataKind kind, int id) =>
      _client.delete('/api/${kind.apiPath}/$id');
}

/// The metadata repository for the current connection; null while disconnected.
final metadataRepositoryProvider = Provider<MetadataRepository?>((ref) {
  final client = ref.watch(instanceClientProvider);
  return client == null ? null : MetadataRepository(client);
});
