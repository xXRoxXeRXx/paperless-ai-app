import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/connection_controller.dart';
import '../../chat/presentation/chat_history_controller.dart';
import '../../documents/presentation/document_invalidation.dart';
import '../data/trash_repository.dart';
import '../data/trashed_document.dart';

/// Outcome of a restore or permanent-delete action on trashed Documents.
sealed class TrashActionOutcome {
  const TrashActionOutcome();
}

/// The Instance answered the request (all, some, or none of the Documents may
/// have succeeded).
final class TrashActionCompleted extends TrashActionOutcome {
  const TrashActionCompleted(this.result);

  final TrashActionResult result;
}

/// The request itself failed (for example offline, unauthorized, or Instance
/// error); local state is untouched.
final class TrashActionFailed extends TrashActionOutcome {
  const TrashActionFailed(this.error);

  final Object error;
}

/// Loads the Instance's Trash and coordinates restore and permanent-delete
/// actions with the rest of the app's cached state.
class TrashController extends AsyncNotifier<TrashPage> {
  @override
  Future<TrashPage> build() async {
    final repository = ref.watch(trashRepositoryProvider);
    if (repository == null) return const TrashPage(items: [], total: 0);
    return repository.fetchTrash();
  }

  /// Reloads the Trash from the Instance. Throws on failure so pull-to-refresh
  /// can report it while keeping the currently shown list.
  Future<void> refresh() async {
    final repository = ref.read(trashRepositoryProvider);
    if (repository == null) return;
    final page = await repository.fetchTrash();
    if (ref.mounted) state = AsyncData(page);
  }

  /// Restores [ids] from Trash back into their Libraries and invalidates
  /// Document lists and aggregate views.
  Future<TrashActionOutcome> restore(List<int> ids) => _runAction(
    (repo) => repo.restore(ids),
    onSucceeded: (succeeded) async {
      ref.read(documentInvalidationProvider).documentsRestored(succeeded);
    },
  );

  /// Permanently deletes [ids] from Trash and invalidates their cached
  /// detail, file, thumbnail, and Document Chat state.
  Future<TrashActionOutcome> purge(List<int> ids) =>
      _runPurge((repo) => repo.purge(ids));

  /// Empties the whole Trash, also the Documents beyond the listed page
  /// where the Instance can (see [TrashRepository.emptyTrash]), with the
  /// same invalidation as [purge]. [listedIds] are the listed Documents
  /// the user may delete.
  Future<TrashActionOutcome> emptyTrash(List<int> listedIds) =>
      _runPurge((repo) => repo.emptyTrash(listedIds: listedIds));

  Future<TrashActionOutcome> _runPurge(
    Future<TrashActionResult> Function(TrashRepository repo) call,
  ) => _runAction(
    call,
    onSucceeded: (succeeded) async {
      ref.read(documentInvalidationProvider).documentsPurged(succeeded);
      for (final id in succeeded) {
        try {
          await ref
              .read(chatHistoryProvider.notifier)
              .delete(DocumentChatKey(id));
        } catch (_) {
          // A Document Chat left on the device is harmless and must not
          // report a completed purge as failed.
        }
      }
    },
  );

  Future<TrashActionOutcome> _runAction(
    Future<TrashActionResult> Function(TrashRepository repo) call, {
    required Future<void> Function(List<int> succeeded) onSucceeded,
  }) async {
    final repository = ref.read(trashRepositoryProvider);
    if (repository == null) {
      return TrashActionFailed(StateError('Not connected'));
    }
    final TrashActionResult result;
    try {
      result = await call(repository);
    } catch (error) {
      return TrashActionFailed(error);
    }
    if (result.succeeded.isNotEmpty && ref.mounted) {
      _removeLocally(result.succeeded);
      await onSucceeded(result.succeeded);
    }
    return TrashActionCompleted(result);
  }

  /// Drops [ids] from the list and from the total; ids beyond the listed
  /// page count too, as they left the Trash all the same.
  void _removeLocally(List<int> ids) {
    final current = state.value;
    if (current == null) return;
    final removed = ids.toSet();
    final items = [
      for (final item in current.items)
        if (!removed.contains(item.id)) item,
    ];
    final total = current.total - removed.length;
    state = AsyncData(
      TrashPage(
        items: items,
        total: total > items.length ? total : items.length,
      ),
    );
  }
}

final trashProvider =
    AsyncNotifierProvider.autoDispose<TrashController, TrashPage>(
      TrashController.new,
      retry: (_, _) => null,
    );

/// State of multiselect mode in the Trash screen.
class TrashMultiselectState {
  const TrashMultiselectState({
    this.selectedIds = const {},
    this.isBusy = false,
  });

  final Set<int> selectedIds;
  final bool isBusy;

  bool get isActive => selectedIds.isNotEmpty;
  int get count => selectedIds.length;
  bool isSelected(int id) => selectedIds.contains(id);
}

/// Manages multiselect mode in the Trash screen. Resets automatically when
/// the connection changes.
class TrashMultiselectController extends Notifier<TrashMultiselectState> {
  @override
  TrashMultiselectState build() {
    ref.watch(connectedCredentialsProvider);
    return const TrashMultiselectState();
  }

  void start(int id) {
    if (state.isBusy) return;
    state = TrashMultiselectState(selectedIds: {id});
  }

  void toggle(int id) {
    if (state.isBusy) return;
    final next = Set<int>.of(state.selectedIds);
    if (!next.remove(id)) next.add(id);
    state = TrashMultiselectState(selectedIds: next);
  }

  void selectAll(Iterable<int> ids) {
    if (state.isBusy) return;
    state = TrashMultiselectState(selectedIds: Set<int>.of(ids));
  }

  void clear() {
    if (state.isBusy) return;
    state = const TrashMultiselectState();
  }

  /// Restores the selected Documents (optionally limited to [ids]). Keeps
  /// failed Documents selected afterwards.
  Future<TrashActionOutcome?> restoreSelected({List<int>? ids}) => _run(
    ids ?? state.selectedIds.toList(),
    (target) => ref.read(trashProvider.notifier).restore(target),
  );

  /// Permanently deletes the selected Documents (optionally limited to [ids]).
  /// Keeps failed Documents selected afterwards.
  Future<TrashActionOutcome?> purgeSelected({List<int>? ids}) => _run(
    ids ?? state.selectedIds.toList(),
    (target) => ref.read(trashProvider.notifier).purge(target),
  );

  Future<TrashActionOutcome?> _run(
    List<int> targetIds,
    Future<TrashActionOutcome> Function(List<int> ids) action,
  ) async {
    if (targetIds.isEmpty || state.isBusy) return null;
    state = TrashMultiselectState(selectedIds: state.selectedIds, isBusy: true);
    final outcome = await action(targetIds);
    if (ref.mounted) {
      final next = switch (outcome) {
        TrashActionCompleted(:final result) => Set<int>.of(
          state.selectedIds,
        )..removeAll(result.succeeded),
        TrashActionFailed() => state.selectedIds,
      };
      state = TrashMultiselectState(selectedIds: next);
    }
    return outcome;
  }
}

final trashMultiselectProvider =
    NotifierProvider.autoDispose<
      TrashMultiselectController,
      TrashMultiselectState
    >(TrashMultiselectController.new);
