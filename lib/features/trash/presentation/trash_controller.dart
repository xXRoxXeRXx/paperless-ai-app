import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/account_work.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/connection/connection_value.dart';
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

/// The user left the Account while the request ran. The Trash and the views
/// of the Account active now are untouched, and there is nothing to tell.
final class TrashActionCutOff extends TrashActionOutcome {
  const TrashActionCutOff();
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
  /// can report it while keeping the currently shown list; stays silent once
  /// the user left the Account.
  Future<void> refresh() async {
    final work = AccountWork.start(ref);
    final repository = work.read(trashRepositoryProvider);
    if (repository == null) return;
    try {
      final page = await work.send(repository.fetchTrash);
      if (ref.mounted && !work.isCutOff) state = AsyncData(page);
    } on AccountChanged {
      // The Trash of the Account active now loads by itself.
    }
  }

  /// Restores [ids] from Trash back into their Libraries and invalidates
  /// Document lists and aggregate views.
  Future<TrashActionOutcome> restore(List<int> ids) => _runAction(
    (repo) => repo.restore(ids),
    onSucceeded: (invalidation, ids) => invalidation.documentsRestored(ids),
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
  ) {
    // Read now: this controller may be gone once the Instance answers.
    final chats = ref.read(chatHistoryProvider.notifier);
    return _runAction(
      call,
      onSucceeded: (invalidation, ids) => invalidation.documentsPurged(ids),
      // In the background, as it can wait for a background run.
      onConfirmed: (ids, work) => unawaited(_forgetChats(chats, ids, work)),
    );
  }

  /// Deletes the Document Chats of the purged Documents [ids] in the Account
  /// of [work].
  static Future<void> _forgetChats(
    ChatHistoryController chats,
    List<int> ids,
    AccountWork work,
  ) async {
    for (final id in ids) {
      try {
        await chats.delete(DocumentChatKey(id), work: work);
      } catch (_) {
        // A Document Chat left on the device is harmless.
      }
    }
  }

  /// Runs [call]. Whatever succeeded goes to [onConfirmed], also when the
  /// user left the Account meanwhile, and to [onSucceeded] only while the
  /// Account is active, to refresh its views.
  Future<TrashActionOutcome> _runAction(
    Future<TrashActionResult> Function(TrashRepository repo) call, {
    required void Function(DocumentInvalidation invalidation, List<int> ids)
    onSucceeded,
    void Function(List<int> ids, AccountWork work)? onConfirmed,
  }) async {
    final work = AccountWork.start(ref);
    final repository = work.read(trashRepositoryProvider);
    if (repository == null) {
      return TrashActionFailed(StateError('Not connected'));
    }
    final TrashActionResult result;
    try {
      result = await work.send(() => call(repository));
    } on AccountChanged {
      return const TrashActionCutOff();
    } catch (error) {
      return TrashActionFailed(error);
    }
    if (result.succeeded.isNotEmpty) {
      onConfirmed?.call(result.succeeded, work);
      if (ref.mounted && work.isActive) {
        _removeLocally(result.succeeded);
        onSucceeded(ref.read(documentInvalidationProvider), result.succeeded);
      }
    }
    return work.isCutOff
        ? const TrashActionCutOff()
        : TrashActionCompleted(result);
  }

  /// Drops [ids] from the list and from the total; ids beyond the listed
  /// page count too, as they left the Trash all the same.
  void _removeLocally(List<int> ids) {
    // Not [AsyncValue.value]: just after an Account switch that may still
    // be the Trash of the Account left.
    final current = state.currentValue;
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
  /// failed Documents selected afterwards. Null when nothing ran or the user
  /// left the Account meanwhile.
  Future<TrashActionOutcome?> restoreSelected({List<int>? ids}) => _run(
    ids ?? state.selectedIds.toList(),
    (target) => ref.read(trashProvider.notifier).restore(target),
  );

  /// Permanently deletes the selected Documents (optionally limited to [ids]).
  /// Keeps failed Documents selected afterwards. Null as for
  /// [restoreSelected].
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
    // The selection now belongs to the Account switched to.
    if (outcome is TrashActionCutOff) return null;
    if (ref.mounted) {
      final next = switch (outcome) {
        TrashActionCompleted(:final result) => Set<int>.of(
          state.selectedIds,
        )..removeAll(result.succeeded),
        TrashActionFailed() || TrashActionCutOff() => state.selectedIds,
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
