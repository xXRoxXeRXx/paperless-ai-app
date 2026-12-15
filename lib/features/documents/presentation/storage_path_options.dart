import '../../../core/capabilities/capabilities.dart';
import '../data/document_metadata.dart';

/// The storage paths a Document of [libraryId] may carry: those of its
/// Library (or of every Library when [libraryId] is null). Empty where
/// the Instance has none ([Capabilities.hasStoragePaths]), the user may
/// not see them or none exist; storage paths are then hidden throughout.
List<MetadataItem> storagePathOptions(
  Capabilities? caps,
  DocumentMetadata? metadata, {
  int? libraryId,
}) {
  if (caps == null || !caps.hasStoragePaths || metadata == null) {
    return const [];
  }
  return metadata.inLibrary(libraryId).storagePaths;
}
