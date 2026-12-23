import 'dart:async';

import 'package:flutter/foundation.dart' show protected;

import '../../../core/capabilities/capabilities.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/upload/upload_library_store.dart';
import '../../../core/upload/upload_queue_store.dart';
import '../../../core/upload/watched_folder_store.dart';
import 'device_tag_upload.dart';
import 'library_upload.dart';
import 'upload_item.dart';
import 'upload_repository.dart';

/// Sends one file of the upload queue: marks it as sending, uploads it,
/// turns the answer or the failure into its next phase, saves that, and
/// then deletes the staged copy and updates its Watched Folder.
///
/// The app and the background run both send through [run], so a file ends
/// the same way in either (ADR 0008). What they do differently is what
/// they override: where the file is saved, and the hooks below.
abstract class QueuedFileSend {
  QueuedFileSend(
    this.item, {
    required this.repository,
    required this.folders,
    required this.capabilities,
    this.cancelToken,
  });

  /// The file as it was before sending.
  final UploadItem item;
  final UploadRepository repository;
  final WatchedFolderStore folders;

  /// Checked for the file's upload Library (see [uploadToLibrary]).
  final Capabilities? capabilities;

  /// Aborts the upload; the file is then left as it is.
  final InstanceCancelToken? cancelToken;

  /// Sends the file. Returns it as it is afterwards, or null when it was
  /// not sent or its outcome was dropped ([abandoned]).
  Future<UploadItem?> run() async {
    final toSend = item.toSend;
    if (toSend == null) return null;
    final (:request, :afterLostAnswer, :afterServerError) = toSend;

    final started = await saveStarted(
      item.withPhase(
        SendingPhase(
          request,
          afterLostAnswer: afterLostAnswer,
          afterServerError: afterServerError,
        ),
      ),
    );
    if (!started || abandoned) return null;

    UploadPhase phase;
    bool? sentToDefault;
    var sentToLibrary = false;
    try {
      final upload = await uploadToLibrary(
        (libraryId) => uploadWithDeviceTag(
          repository,
          request.file,
          origin: item.origin,
          folders: folders,
          idempotencyKey: request.idempotencyKey,
          afterLostAnswer: afterLostAnswer || afterServerError,
          libraryId: libraryId,
          cancelToken: cancelToken,
          onProgress: onProgress,
        ),
        library: item.library,
        capabilities: capabilities,
      );
      if (abandoned) return null;
      sentToDefault = upload.sentToDefault;
      sentToLibrary = upload.sentToLibrary;
      phase = phaseAfterUpload(
        upload.result,
        request,
        afterLostAnswer: afterLostAnswer,
        afterServerError: afterServerError,
        canTrack: canTrack,
      );
    } on Object catch (error) {
      if (abandoned) return null;
      if (cancelToken != null && error is InstanceRequestCancelled) return null;
      phase = phaseAfterError(
        error,
        SendFailedPhase(
          request: request,
          error: error,
          afterLostAnswer: afterLostAnswer || answerMayBeLost(error),
          afterServerError: afterServerError || error is InternalError,
        ),
      );
    }

    // Without a request left, the Instance kept or refused the file: its
    // count of failed runs starts over, and the staged copy is done with.
    final answered = item.withPhase(phase, sentToDefaultLibrary: sentToDefault);
    final finished = answered.request == null;
    final origin = item.origin;
    final done = answered.withPhase(
      phase,
      failedRuns: finished
          ? 0
          : item.failedRuns + (countsFailedRuns && origin != null ? 1 : 0),
    );

    final kept = await saveEnded(done);
    final stagedPath = request.stagedPath;
    if (stagedPath != null && (finished || !kept)) {
      await deleteStaged(stagedPath);
    }
    if (origin != null) {
      if (done.settled) await recordUploaded(origin.sha256);
      final library = item.library;
      if (library != null && (sentToLibrary || (sentToDefault ?? false))) {
        await noteLibrary(origin, library, available: sentToLibrary);
      }
    }
    return done;
  }

  /// Whether the Account's Processing Status can be followed; read once the
  /// Instance answered.
  @protected
  bool get canTrack;

  /// Whether a failure adds to [UploadItem.failedRuns]: only background
  /// runs are counted.
  @protected
  bool get countsFailedRuns;

  /// Whether the outcome no longer matters to this sender, so nothing more
  /// is saved, deleted or recorded.
  @protected
  bool get abandoned => false;

  /// Takes the share of the file sent so far, from 0 to 1.
  @protected
  void onProgress(double share);

  /// The phase after the attempt failed with [error]: [failed], unless the
  /// sender tries again by itself.
  @protected
  UploadPhase phaseAfterError(Object error, SendFailedPhase failed) => failed;

  /// Saves [sending], the file as it is while being sent. False when it is
  /// no longer in the queue: it is then not sent.
  @protected
  FutureOr<bool> saveStarted(UploadItem sending);

  /// Saves [done], the file as it is after the attempt. False when it is no
  /// longer in the queue: its staged copy is then deleted in any case.
  @protected
  FutureOr<bool> saveEnded(UploadItem done);

  /// Deletes the staged copy at [path]; must not throw when that fails.
  @protected
  FutureOr<void> deleteStaged(String path);

  /// Adds [sha256] to the upload record of the Watched Folders (see
  /// [UploadItem.settled]).
  @protected
  FutureOr<void> recordUploaded(String sha256);

  /// The upload [library] the file was queued with took it ([available]),
  /// or the Instance's default Library took it in its place.
  @protected
  FutureOr<void> noteLibrary(
    UploadOrigin origin,
    UploadLibrary library, {
    required bool available,
  });
}
