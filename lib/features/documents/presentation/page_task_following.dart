import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/account_work.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/instance_error.dart';
import '../../trash/data/trash_repository.dart';
import '../data/document_pages_repository.dart';
import 'document_invalidation.dart';

/// How long to wait between two checks of an edit the Instance processes.
final pageEditCheckIntervalProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 2),
);

/// After this many checks the app stops waiting for the Instance (about five
/// minutes at the usual interval). A page edit is followed again on the next
/// start or Account switch.
const pageEditMaxChecks = 150;

/// How long to wait between two checks whether a Document changed after
/// all, once the answer to an edit was lost.
final pageEditLostCheckIntervalProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 10),
);

/// After this many of those checks (about five minutes) the app stops
/// looking.
const pageEditLostMaxChecks = 30;

/// Completes with true once [account] is the active one, at once when it
/// is already; with false once it is signed out, as it never becomes active
/// again then, or [ref] is gone. Until then the ids and the repository of a
/// task started in [account] mean nothing here.
Future<bool> untilAccountActive(Ref ref, String account) async {
  if (!ref.mounted) return false;
  // Not [activeAccountIdProvider]: while disconnected that is the legacy
  // id, which [account] may have had.
  bool? resultFor(ConnectionStatus? status) => switch (status) {
    Connected(account: final active) when active.id == account => true,
    Connected(:final accounts) when accounts.any((a) => a.id == account) =>
      null,
    Connected() || Disconnected() => false,
    // Still loading.
    null => null,
  };
  final now = resultFor(ref.read(connectionControllerProvider).value);
  if (now != null) return now;
  final ended = Completer<bool>();
  void complete(bool value) {
    if (!ended.isCompleted) ended.complete(value);
  }

  // Not [Ref.listen]: that pauses while nobody shows the provider of [ref].
  final subscription = ref.container.listen(connectionControllerProvider, (
    _,
    connection,
  ) {
    if (resultFor(connection.value) case final result?) complete(result);
  });
  final removeListener = ref.onDispose(() => complete(false));
  final result = await ended.future;
  subscription.close();
  if (!ref.mounted) return false;
  removeListener();
  return result;
}

/// How [queued] on Document [documentId] of [account] ended, checked every
/// [pageEditCheckIntervalProvider] for at most [pageEditMaxChecks] times
/// ([PageEditRunning] when it had not ended by then); null once [account] is
/// signed out or [ref] is gone. Pauses while another Account is active and
/// goes on when the user returns, so it always ends in [account]. A failed
/// check goes to [onCheckFailed] and is checked again.
///
/// After each check the Instance answered without ending it, [giveUp] is
/// asked whether to stop checking; `listed` is false when the Instance
/// answered that it does not know the task or the Document, or does not show
/// them to the user. A check that failed for another reason, such as a lost
/// connection, a timeout or a server error, says nothing about the edit:
/// [giveUp] is not asked then.
Future<PageEditProgress?> checkPageTaskUntilDone(
  Ref ref,
  String account,
  int documentId,
  PageEditQueued queued, {
  required void Function(Object error) onCheckFailed,
  bool Function({required bool listed})? giveUp,
}) async {
  final interval = ref.read(pageEditCheckIntervalProvider);
  PageEditProgress progress = const PageEditRunning();
  for (var check = 0; check < pageEditMaxChecks; check++) {
    await Future<void>.delayed(interval);
    if (!await untilAccountActive(ref, account)) return null;
    // Read each time: an Account switch closes the earlier one.
    final repository = ref.read(documentPagesRepositoryProvider);
    if (repository == null) continue;
    try {
      progress = await repository.checkProgress(documentId, queued);
    } catch (error) {
      if (!ref.mounted) return null;
      // A failed check is not a failed edit: check again.
      onCheckFailed(error);
      final gone = error is NotFoundError || error is ForbiddenError;
      if (gone && (giveUp?.call(listed: false) ?? false)) break;
      continue;
    }
    if (progress case PageEditRunning(:final listed)) {
      if (giveUp?.call(listed: listed) ?? false) break;
    } else {
      break;
    }
  }
  return await untilAccountActive(ref, account) ? progress : null;
}

/// Waits until the Instance confirms that the Documents [ids], the originals
/// of a split or merge started as [work], are in the Trash, and tells
/// [DocumentInvalidation] of each.
///
/// Neither its answer nor a finished task confirms that: Paperless-ngx only
/// queues the new Documents then, and trashes the originals once it stored
/// them, or never when that fails. So the Trash is read every
/// [pageEditLostCheckIntervalProvider], at most [pageEditLostMaxChecks]
/// times, until it lists them; that a Document is not found proves nothing,
/// as a proxy in front of the Instance answers 404, too. Pauses while
/// another Account is active and ends once [work]'s is signed out or [ref]
/// is gone. Documents not listed by then, also those beyond the page
/// [TrashRepository.fetchTrash] reads, keep their pin and Document Chat.
Future<void> followTrashedOriginals(
  Ref ref,
  Iterable<int> ids, {
  required AccountWork work,
}) async {
  final account = work.accountId;
  if (account == null || !ref.mounted) return;
  final invalidation = ref.read(documentInvalidationProvider);
  final interval = ref.read(pageEditLostCheckIntervalProvider);
  final left = ids.toSet();
  for (var check = 0; check < pageEditLostMaxChecks; check++) {
    if (check > 0) await waitWhileMounted(ref, interval);
    if (!await untilAccountActive(ref, account)) return;
    // Read each time: an Account switch closes the earlier one.
    final repository = ref.read(trashRepositoryProvider);
    if (repository == null) continue;
    final Set<int> trashed;
    try {
      final page = await repository.fetchTrash();
      trashed = left.intersection({for (final item in page.items) item.id});
    } on Object {
      // Without a connection, for example: check again.
      continue;
    }
    if (trashed.isEmpty) continue;
    await invalidation.documentsTrashed(trashed, work: work);
    left.removeAll(trashed);
    if (left.isEmpty) return;
  }
}

/// Waits [duration]; ends early once [ref] is disposed.
Future<void> waitWhileMounted(Ref ref, Duration duration) async {
  if (!ref.mounted) return;
  final done = Completer<void>();
  final timer = Timer(duration, done.complete);
  final removeListener = ref.onDispose(() {
    timer.cancel();
    if (!done.isCompleted) done.complete();
  });
  await done.future;
  if (ref.mounted) removeListener();
}
