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
class OpenSavedView extends Notifier<SavedView?> {
  @override
  SavedView? build() {
    // A view belongs to the Instance it was opened on.
    ref.watch(connectedCredentialsProvider);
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
