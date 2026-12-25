import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/account_work.dart';
import '../../../core/connection/connection_value.dart';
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
/// Once the user left the Account ([AccountWork]), the list stays as it is and
/// a failure is an [AccountChanged].
class ShareLinksController extends AsyncNotifier<List<ShareLink>> {
  ShareLinksController(this.documentId);

  final int documentId;

  ShareLinksRepository _repositoryOf(AccountWork work) {
    final repository = work.read(shareLinksRepositoryProvider);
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
    final work = AccountWork.start(ref);
    final repository = _repositoryOf(work);
    final link = await work.send(
      () => repository.createShareLink(
        documentId,
        expiresInDays: expiry.days,
        fileVersion: fileVersion,
      ),
    );
    if (!ref.mounted || !work.isActive) return;
    _change((links) => [link, ...links]);
    ref.invalidate(shareLinksOverviewProvider);
  }

  /// Revokes the link [id], so it stops working at once.
  Future<void> revoke(int id) async {
    final work = AccountWork.start(ref);
    final repository = _repositoryOf(work);
    await work.send(() => repository.revokeShareLink(id));
    if (!ref.mounted || !work.isActive) return;
    _change(
      (links) => [
        for (final link in links)
          if (link.id != id) link,
      ],
    );
    ref.invalidate(shareLinksOverviewProvider);
  }

  /// Shows [change] of the links listed now, or loads them again when none
  /// are loaded for this Account.
  void _change(List<ShareLink> Function(List<ShareLink> links) change) {
    if (state.currentValue case final links?) {
      state = AsyncData(change(links));
    } else {
      ref.invalidateSelf();
    }
  }
}

/// The [ShareLinksController] of one Document.
final shareLinksProvider = AsyncNotifierProvider.autoDispose
    .family<ShareLinksController, List<ShareLink>, int>(
      ShareLinksController.new,
      retry: (_, _) => null,
    );
