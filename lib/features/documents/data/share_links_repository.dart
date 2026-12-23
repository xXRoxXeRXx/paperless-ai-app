import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock/now.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/cursor_page.dart';
import '../../../core/instance/instance_connection.dart';
import 'documents_repository.dart';
import 'paperless_ai/paperless_ai_share_links_repository.dart';
import 'paperless_ngx/paperless_ngx_share_links_repository.dart';
import 'share_link.dart';

/// Lists, creates and revokes Share Links. One implementation per Instance
/// Type.
abstract interface class ShareLinksRepository {
  /// One page of Share Links across all Documents the user may share,
  /// newest first; only [expired] or only active ones when it is set.
  Future<CursorPage<ShareLink>> fetchAllShareLinks({
    bool? expired,
    String? cursor,
    int limit = DocumentsRepository.pageSize,
  });

  /// The Share Links of Document [documentId], newest first.
  Future<List<ShareLink>> fetchShareLinks(int documentId);

  /// A new Share Link to [fileVersion] of Document [documentId] that stops
  /// working after [expiresInDays] days, or works until revoked when null.
  Future<ShareLink> createShareLink(
    int documentId, {
    int? expiresInDays,
    ShareLinkFileVersion fileVersion = ShareLinkFileVersion.archive,
  });

  /// Revokes a Share Link, so it stops working at once.
  Future<void> revokeShareLink(int id);
}

/// The repository for the current connection; null while disconnected.
final shareLinksRepositoryProvider = Provider<ShareLinksRepository?>((ref) {
  return switch (ref.watch(instanceConnectionProvider)) {
    PaperlessAiConnection(:final client) => PaperlessAiShareLinksRepository(
      client,
    ),
    PaperlessNgxConnection(:final client) => PaperlessNgxShareLinksRepository(
      client,
      now: ref.watch(nowProvider),
    ),
    null => null,
  };
});
