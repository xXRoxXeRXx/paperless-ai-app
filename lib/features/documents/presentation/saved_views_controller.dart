import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/connection/connection_controller.dart';
import '../data/documents_repository.dart';
import '../data/saved_view.dart';

/// The Saved Views of the Instance, as the app lists them: pinned first,
/// then by name. Empty while disconnected and when the Capabilities do not
/// allow reading them. Read with the other names of the Account, so it
/// follows the active Account; pull to refresh reads it again.
final savedViewsProvider = FutureProvider<List<SavedView>>((ref) async {
  final repository = ref.watch(documentsRepositoryProvider);
  final allowed = ref.watch(
    capabilitiesProvider.select((c) => c.current?.canReadSavedViews ?? false),
  );
  if (repository == null || !allowed) return const [];
  return sortSavedViews(await repository.fetchSavedViews());
}, retry: (_, _) => null);

/// The Saved View the Document list shows; null while it shows the app's
/// own query. Opening a view leaves that query as it is, so closing the
/// view returns to it. Any change of the query closes the view, since a
/// view is never combined with the app's own filters or search.
///
/// When the views are read again, the open one follows its new version on
/// the Instance, and closes once it is gone or can no longer be opened.
class OpenSavedView extends Notifier<SavedView?> {
  @override
  SavedView? build() {
    // A view belongs to the Instance it was opened on.
    ref.watch(connectedCredentialsProvider);
    ref.listen(savedViewsProvider, (_, views) {
      final open = state;
      if (open == null || views.isLoading || views.hasError) return;
      final current = views.value?.where((v) => v.id == open.id).firstOrNull;
      if (current == null || !current.canOpen) {
        state = null;
      } else if (current != open) {
        state = current;
      }
    });
    return null;
  }

  /// Shows [view] in the Document list, if the app can open it.
  void open(SavedView view) {
    if (view.canOpen) state = view;
  }

  /// Back to the app's own query.
  void close() {
    if (state != null) state = null;
  }
}

final openSavedViewProvider = NotifierProvider<OpenSavedView, SavedView?>(
  OpenSavedView.new,
);

/// Saves, renames and deletes Saved Views on the Instance, then reads the
/// views again, so the sheet and an open view follow.
class SavedViewActions {
  SavedViewActions(this._ref);

  final Ref _ref;

  DocumentsRepository get _repository =>
      _ref.read(documentsRepositoryProvider) ??
      (throw StateError('Not connected'));

  /// Saves [draft] and opens the new view, as if picked in the sheet.
  Future<SavedView> save(SavedViewDraft draft) async {
    final view = await _repository.createSavedView(draft);
    await _reload();
    _ref.read(openSavedViewProvider.notifier).open(view);
    return view;
  }

  /// Renames [view]; an open one keeps showing under its new name.
  Future<void> rename(SavedView view, String name) async {
    await _repository.renameSavedView(view.id, name);
    await _reload();
  }

  /// Deletes [view]; an open one closes.
  Future<void> delete(SavedView view) async {
    await _repository.deleteSavedView(view.id);
    await _reload();
  }

  /// The change is made on the Instance: a list that fails to load now
  /// does not fail it, and the next pull to refresh reads it again.
  Future<void> _reload() => _ref
      .refresh(savedViewsProvider.future)
      .then<void>((_) {}, onError: (_) {});
}

final savedViewActionsProvider = Provider<SavedViewActions>(
  SavedViewActions.new,
);
