import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/share_links_repository.dart';
import '../data/share_link.dart';
import 'share_links_overview_controller.dart';

/// How long a new Share Link works.
enum ShareLinkExpiry {
  oneDay(1),
  sevenDays(7),
  thirtyDays(30),
  oneYear(365),
  untilRevoked(null);

  const ShareLinkExpiry(this.days);

  /// Days until the link stops working; null when it works until revoked.
  final int? days;
}

/// The Share Links of one Document, newest first. Creating and revoking
/// update the list in place; they throw the Instance's error on failure.
class ShareLinksController extends AsyncNotifier<List<ShareLink>> {
  ShareLinksController(this.documentId);

  final int documentId;

  ShareLinksRepository get _repository {
    final repository = ref.read(shareLinksRepositoryProvider);
    if (repository == null) throw StateError('Not connected');
    return repository;
  }

  @override
  Future<List<ShareLink>> build() {
    final repository = ref.watch(shareLinksRepositoryProvider);
    if (repository == null) throw StateError('Not connected');
    return repository.fetchShareLinks(documentId);
  }

  /// Creates a link to [fileVersion] that works for [expiry].
  Future<void> create({
    required ShareLinkExpiry expiry,
    required ShareLinkFileVersion fileVersion,
  }) async {
    final link = await _repository.createShareLink(
      documentId,
      expiresInDays: expiry.days,
      fileVersion: fileVersion,
    );
    if (!ref.mounted) return;
    state = AsyncData([link, ...?state.value]);
    ref.invalidate(shareLinksOverviewProvider);
  }

  /// Revokes the link [id], so it stops working at once.
  Future<void> revoke(int id) async {
    await _repository.revokeShareLink(id);
    if (!ref.mounted) return;
    state = AsyncData([
      for (final link in state.value ?? const <ShareLink>[])
        if (link.id != id) link,
    ]);
    ref.invalidate(shareLinksOverviewProvider);
  }
}

/// The [ShareLinksController] of one Document.
final shareLinksProvider = AsyncNotifierProvider.autoDispose
    .family<ShareLinksController, List<ShareLink>, int>(
      ShareLinksController.new,
      retry: (_, _) => null,
    );
