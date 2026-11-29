import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/share/share_service.dart';
import '../data/document_detail.dart';
import '../data/document_file.dart';
import '../data/documents_repository.dart';

/// The metadata of one Document. Fails while disconnected.
final documentDetailProvider = FutureProvider.autoDispose
    .family<DocumentDetail, int>((ref, id) {
      final repository = ref.watch(documentsRepositoryProvider);
      if (repository == null) throw StateError('Not connected');
      return repository.fetchDocument(id);
    }, retry: (_, _) => null);

/// The file of one Document, from the cache when it was opened recently.
final documentFileProvider = FutureProvider.autoDispose
    .family<DocumentFile, int>((ref, id) {
      final repository = ref.watch(documentsRepositoryProvider);
      if (repository == null) throw StateError('Not connected');
      return repository.file(id);
    }, retry: (_, _) => null);

/// [file] ready to hand to another app, named after the uploaded file
/// (or the title) with the extension of what the Instance served: the
/// archived PDF of a scanned image is shared as `.pdf`. Without a usable
/// name it gets [fallbackName], a translated name such as `Document-42`.
SharedFile sharedDocumentFile({
  required DocumentFile file,
  required String fallbackName,
  DocumentDetail? detail,
}) {
  final original = detail?.originalFileName;
  var base = original ?? detail?.title ?? '';
  String? originalExtension;
  final dot = base.lastIndexOf('.');
  if (original != null && dot > 0) {
    final candidate = base.substring(dot + 1);
    // The Instance controls this text: only a short alphanumeric extension
    // may reach the file name.
    if (RegExp(r'^[A-Za-z0-9]{1,10}$').hasMatch(candidate)) {
      originalExtension = candidate;
    }
    base = base.substring(0, dot);
  }
  base = base.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_').trim();
  if (base.isEmpty || RegExp(r'^\.+$').hasMatch(base)) base = fallbackName;
  final extension = file.extension ?? originalExtension;
  return SharedFile(
    bytes: file.bytes,
    name: extension == null ? base : '$base.$extension',
    mimeType: file.mimeType,
  );
}
