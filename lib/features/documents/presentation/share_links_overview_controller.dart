import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/account_work.dart';
import '../../../core/instance/cursor_page.dart';
import '../../../core/paging/cursor_list_controller.dart';
import '../data/documents_repository.dart';
import '../data/share_links_repository.dart';
import '../data/share_link.dart';
import 'share_links_controller.dart';

/// Which Share Links the app-wide overview shows.
enum ShareLinksFilter { active, expired }

/// How many Share Links one overview page holds.
final shareLinksPageSizeProvider = Provider<int>(
  (ref) => DocumentsRepository.pageSize,
);

/// The loaded part of the app-wide Share Links list for one [ShareLinksFilter].
typedef ShareLinksOverviewState = CursorListState<ShareLink>;

/// Paged list of Share Links across all writable Libraries for [filter]
/// (`GET /api/share-links`), newest first.
class ShareLinksOverviewController extends CursorListController<ShareLink> {
  ShareLinksOverviewController(this.filter);

  final ShareLinksFilter filter;
  ShareLinksRepository? _repository;

  @override
  Future<ShareLinksOverviewState> build() {
    _repository = ref.watch(shareLinksRepositoryProvider);
    return loadFirstPage();
  }

  @override
  Future<CursorPage<ShareLink>> fetchPage(String? cursor) async {
    final repository = _repository;
    if (repository == null) return const CursorPage(items: []);
    return repository.fetchAllShareLinks(
      expired: filter == ShareLinksFilter.expired,
      cursor: cursor,
      limit: ref.read(shareLinksPageSizeProvider),
    );
  }

  @override
  Object idOf(ShareLink item) => item.id;

  /// Revokes [link], removes it from this list in place, and invalidates the
  /// per-Document [shareLinksProvider] so both views stay in sync.
  /// Once the user left the Account ([AccountWork]), both stay as they are and
  /// a failure is an [AccountChanged].
  Future<void> revoke(ShareLink link) async {
    final work = AccountWork.start(ref);
    final repository = work.read(shareLinksRepositoryProvider);
    if (repository == null) throw StateError('Not connected');
    await work.send(() => repository.revokeShareLink(link.id));
    if (!ref.mounted || !work.isActive) return;
    if (state.isReloading) {
      // Still showing the links from before an Account switch.
      ref.invalidateSelf();
    } else {
      removeWhere((item) => item.id == link.id);
    }
    ref.invalidate(shareLinksProvider(link.documentId));
  }
}

/// The app-wide Share Links overview for one [ShareLinksFilter].
final shareLinksOverviewProvider = AsyncNotifierProvider.autoDispose
    .family<
      ShareLinksOverviewController,
      ShareLinksOverviewState,
      ShareLinksFilter
    >(ShareLinksOverviewController.new, retry: (_, _) => null);
