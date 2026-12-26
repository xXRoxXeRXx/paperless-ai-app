import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_info/app_version.dart';
import '../../../core/clock/now.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/logging/log_redaction.dart';
import '../../../core/preferences/preference_store.dart';
import '../../../core/store_review/store_review.dart';
import '../../connect/presentation/connect_flow_controller.dart';
import '../../upload/presentation/upload_controller.dart';
import '../data/review_prompt.dart';

bool _inForeground() {
  final state = WidgetsBinding.instance.lifecycleState;
  return state == null || state == AppLifecycleState.resumed;
}

/// The app's [ReviewPrompt], for as long as the app runs.
final reviewPromptProvider = Provider<ReviewPrompt>(
  (ref) => ReviewPrompt(
    preferences: ref.watch(preferenceStoreProvider),
    store: ref.watch(storeReviewProvider),
    now: ref.watch(nowProvider),
    appVersion: () => ref.read(appVersionProvider.future),
    isForeground: _inForeground,
  ),
);

/// Tells the [ReviewPrompt] what happens in the app: days it is used,
/// uploads and failed sign-ins. Only watches: uploads and sign-ins do not
/// know of it, and it starts neither.
///
/// A manual upload the background run of Watched Folders sent while the app
/// was closed is not counted; the user then only is asked a little later.
final reviewPromptTriggersProvider = Provider<void>((ref) {
  final prompt = ref.watch(reviewPromptProvider);

  Future<void> guarded(Future<void> Function() run) async {
    try {
      await run();
    } on Object catch (error) {
      // Asking for a review must never get in the user's way.
      if (!ref.mounted) return;
      await ref
          .read(appLoggerProvider)
          .warning(
            'review',
            'Failed to handle the review prompt',
            detail: describeErrorForLog(error),
          );
    }
  }

  final lifecycle = AppLifecycleListener(
    onResume: () => unawaited(guarded(prompt.noteForeground)),
  );
  ref.onDispose(lifecycle.dispose);
  if (_inForeground()) unawaited(guarded(prompt.noteForeground));

  ref.listen(uploadControllerProvider, weak: true, (previous, next) {
    final before = {
      for (final item in previous?.items ?? const <UploadItem>[]) item.id: item,
    };
    for (final item in next.items) {
      final old = before[item.id];
      if (identical(old, item)) continue;
      if (_justFailed(old, item)) prompt.noteProblem();
      if (_justAccepted(old, item)) {
        unawaited(guarded(prompt.noteManualUpload));
      }
    }
  });
  ref.listen(connectFlowControllerProvider, weak: true, (_, next) {
    if (next.requestError != null) prompt.noteProblem();
  });
});

/// Whether [item], [old] before, went wrong just now. A problem restored
/// from the stored queue is not new; it carries no error.
bool _justFailed(UploadItem? old, UploadItem item) => old == null
    ? switch (item.phase) {
        SendFailedPhase(:final error) => error != null,
        _ => false,
      }
    : item.stage.isProblem && !old.stage.isProblem;

/// Whether the Instance took [item], a file the user chose, just now. A
/// file it already holds does not count.
bool _justAccepted(UploadItem? old, UploadItem item) =>
    item.origin == null &&
    old != null &&
    !old.reachedInstance &&
    item.reachedInstance &&
    item.phase is! DuplicatePhase;
