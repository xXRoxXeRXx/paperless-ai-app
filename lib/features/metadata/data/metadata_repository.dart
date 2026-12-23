import 'dart:ui' show Color;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/instance_connection.dart';
import '../../documents/data/document_metadata.dart';
import 'paperless_ai/paperless_ai_metadata_repository.dart';
import 'paperless_ngx/paperless_ngx_metadata_repository.dart';

export '../../documents/data/document_metadata.dart' show MetadataItem;

/// Which taxonomy collection is being viewed or edited.
enum MetadataKind {
  tags(hasColor: true),
  correspondents,
  documentTypes;

  const MetadataKind({this.hasColor = false});

  /// Whether entries of this kind carry an optional colour (tags only).
  final bool hasColor;
}

/// Formats [color] as a lowercase `#rrggbb` hex string, the form the
/// repositories take colours in.
String colorToHex(Color color) {
  final r = (color.r * 255).round().clamp(0, 255);
  final g = (color.g * 255).round().clamp(0, 255);
  final b = (color.b * 255).round().clamp(0, 255);
  String hex(int c) => c.toRadixString(16).padLeft(2, '0');
  return '#${hex(r)}${hex(g)}${hex(b)}';
}

/// Reads, creates, updates and deletes tags, correspondents and document
/// types. One implementation per Instance Type.
abstract interface class MetadataRepository {
  /// All entries of [kind] the user may read, across every readable
  /// Library.
  Future<List<MetadataItem>> fetch(MetadataKind kind);

  /// Creates a new entry of [kind] called [name], in [libraryId] when the
  /// Instance has Libraries. [colorHex] (`#rrggbb`) applies to tags only.
  Future<MetadataItem> create(
    MetadataKind kind, {
    required String name,
    int? libraryId,
    String? colorHex,
  });

  /// Renames an existing entry and, for tags, sets ([colorHex]) or clears
  /// ([clearColor]) its colour.
  Future<void> update(
    MetadataKind kind,
    int id, {
    required String name,
    String? colorHex,
    bool clearColor = false,
  });

  /// Deletes an entry on the Instance.
  Future<void> delete(MetadataKind kind, int id);
}

/// The metadata repository for the current connection; null while disconnected.
final metadataRepositoryProvider = Provider<MetadataRepository?>((ref) {
  return switch (ref.watch(instanceConnectionProvider)) {
    PaperlessAiConnection(:final client) => PaperlessAiMetadataRepository(
      client,
    ),
    PaperlessNgxConnection(:final client) => PaperlessNgxMetadataRepository(
      client,
    ),
    null => null,
  };
});
