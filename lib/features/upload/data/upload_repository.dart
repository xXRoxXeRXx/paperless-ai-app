import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/credentials/credentials.dart';
import '../../../core/instance/instance_client.dart';
import '../../../core/instance/instance_client_factory.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/processing_status.dart';
import '../../../core/upload/upload_file.dart';
import 'paperless_ai/paperless_ai_upload_repository.dart';
import 'paperless_ngx/paperless_ngx_upload_repository.dart';

export '../../../core/instance/instance_client.dart'
    show InstanceCancelToken, InstanceRequestCancelled;
export '../../../core/instance/processing_status.dart' show ProcessingStatus;
export '../../../core/upload/upload_file.dart';

/// What an upload's Processing Status is read from: the Document it was
/// stored as (Paperless-AI) or the task that consumes it (Paperless-ngx).
sealed class ProcessingTarget {
  const ProcessingTarget();
}

/// The stored Document [documentId], whose Processing Status the Instance
/// reports.
final class DocumentTarget extends ProcessingTarget {
  const DocumentTarget(this.documentId);

  final int documentId;

  @override
  bool operator ==(Object other) =>
      other is DocumentTarget && other.documentId == documentId;

  @override
  int get hashCode => documentId.hashCode;

  @override
  String toString() => 'DocumentTarget($documentId)';
}

/// The Paperless-ngx task [taskId] that consumes the file.
final class TaskTarget extends ProcessingTarget {
  const TaskTarget(this.taskId);

  final String taskId;

  @override
  bool operator ==(Object other) =>
      other is TaskTarget && other.taskId == taskId;

  @override
  int get hashCode => taskId.hashCode;

  @override
  String toString() => 'TaskTarget($taskId)';
}

/// What the Instance did with one uploaded file.
sealed class UploadResult {
  const UploadResult();
}

/// Stored as a new Document in the Built-in Archive; it is processed
/// afterwards (see its Processing Status).
class UploadStored extends UploadResult {
  const UploadStored(this.documentId);
  final int documentId;

  /// Where its Processing Status is read from.
  ProcessingTarget get target => DocumentTarget(documentId);
}

/// The Instance already holds this file.
class UploadDuplicate extends UploadResult {
  const UploadDuplicate(this.documentId);

  /// The Document that holds it, when the Instance named it.
  final int? documentId;
}

/// The Instance does not accept the file, for example its type.
class UploadRejected extends UploadResult {
  const UploadRejected(this.reason);
  final String? reason;
}

/// The Instance accepted the file but could not store it. Retrying may
/// help.
class UploadFailed extends UploadResult {
  const UploadFailed(this.reason);
  final String? reason;
}

/// Handed on to Paperless-ngx, which processes it on its own: in Companion
/// Mode, or uploaded to a Paperless-ngx Instance directly.
class UploadForwarded extends UploadResult {
  const UploadForwarded({this.target});

  /// Where its Processing Status is read from: the Paperless-ngx task that
  /// consumes the file. Null in Companion Mode, where it is not followed.
  final ProcessingTarget? target;
}

/// How processing of an upload ended, read from a task.
class ProcessingUpdate {
  const ProcessingUpdate(this.status, {this.documentId});

  final ProcessingStatus status;

  /// The Document it was stored as, when the Instance names it.
  final int? documentId;
}

/// A tag an upload carries: Paperless-AI is sent its [name] and creates the
/// tag when it is missing; Paperless-ngx is sent its [id], and a tag
/// without one is left out there.
class UploadTag {
  const UploadTag({required this.name, this.id});

  final String name;
  final int? id;
}

/// Paperless-ngx no longer has the tag an upload named
/// ([UploadTag.id]): nothing was stored. Uploading again without the tag
/// stores the file.
class UploadTagNotFoundError implements Exception {
  const UploadTagNotFoundError();

  @override
  String toString() => 'UploadTagNotFoundError';
}

/// Adds Documents to the Instance and reads their Processing Status. One
/// implementation per Instance Type.
abstract interface class UploadRepository {
  /// Uploads one [file]. A retry of the same file with the same
  /// [idempotencyKey] never creates a second Document where the Instance
  /// supports it.
  ///
  /// [afterLostAnswer] tells that the answer to an earlier attempt was lost
  /// (none came, or a 5xx), so it may have stored the file already. Where
  /// the Instance has no idempotent upload, the repository then looks for
  /// that Document first and answers [UploadDuplicate] of it.
  ///
  /// The Document is given [tags]; see [UploadTag]. Throws
  /// [UploadTagNotFoundError] when the Instance no longer has one of them.
  ///
  /// [libraryId] names the Library of the Built-in Archive to store it in;
  /// without one, the Instance picks its default Library. Other Instances
  /// ignore it.
  ///
  /// [onProgress] gets the share sent so far, from 0 to 1. Cancelling
  /// [cancelToken] aborts the request and throws [InstanceRequestCancelled].
  /// Throws an [InstanceError] when the request fails.
  Future<UploadResult> upload(
    UploadFile file, {
    required String idempotencyKey,
    bool afterLostAnswer = false,
    List<UploadTag> tags = const [],
    int? libraryId,
    InstanceCancelToken? cancelToken,
    void Function(double sent)? onProgress,
  });

  /// How processing of the upload [target] ended; null while it is still
  /// pending. A target this Instance Type does not keep (a task on
  /// Paperless-AI, a Document on Paperless-ngx) is [NotFoundError]: there
  /// is nothing to follow.
  Future<ProcessingUpdate?> fetchProcessingUpdate(ProcessingTarget target);

  /// The SHA-256 of each of [files] the Instance already holds as a
  /// Document the user can read, so it need not be uploaded. Empty when
  /// the Instance cannot tell, such as Companion Mode in front of
  /// Paperless-ngx 2.x. Check [Capabilities.canLookUpFiles] first.
  ///
  /// Throws an [InstanceError] when a request fails.
  Future<Set<String>> filesHeld(List<FileChecksums> files);
}

/// What identifies one file's content to an Instance: its SHA-256 in
/// lower-case hex, and its MD5, which only Paperless-ngx 2.x keeps and
/// which is therefore computed only when asked for.
class FileChecksums {
  const FileChecksums({required this.sha256, required this.md5});

  final String sha256;
  final Future<String> Function() md5;
}

/// The [UploadRepository] of any stored Account's Instance, the active one
/// or not, built from that Account's [Credentials] with [clients]: it
/// uploads only to that Instance, with that Account's secret.
///
/// Needs no Riverpod or UI, so a background isolate can use it. It owns
/// its Instance client: [close] it when done.
final class AccountUploadRepository implements UploadRepository {
  factory AccountUploadRepository(
    Credentials credentials,
    InstanceClientFactory clients,
  ) {
    switch (credentials.instanceType) {
      case InstanceType.paperlessAi:
        final client = clients.paperlessAi(credentials);
        return AccountUploadRepository._(
          PaperlessAiUploadRepository(client: client),
          () => detectCapabilities(client),
          client.close,
        );
      case InstanceType.paperlessNgx:
        final client = clients.paperlessNgx(credentials);
        return AccountUploadRepository._(
          PaperlessNgxUploadRepository(client: client),
          () => detectNgxCapabilities(client),
          client.close,
        );
    }
  }

  AccountUploadRepository._(this._repository, this._detect, this._close);

  final UploadRepository _repository;
  final Future<Capabilities> Function() _detect;
  final void Function() _close;

  /// Detects what the Account may do on its Instance, as the app does on
  /// connecting.
  Future<Capabilities> capabilities() => _detect();

  @override
  Future<UploadResult> upload(
    UploadFile file, {
    required String idempotencyKey,
    bool afterLostAnswer = false,
    List<UploadTag> tags = const [],
    int? libraryId,
    InstanceCancelToken? cancelToken,
    void Function(double sent)? onProgress,
  }) => _repository.upload(
    file,
    idempotencyKey: idempotencyKey,
    afterLostAnswer: afterLostAnswer,
    tags: tags,
    libraryId: libraryId,
    cancelToken: cancelToken,
    onProgress: onProgress,
  );

  @override
  Future<ProcessingUpdate?> fetchProcessingUpdate(ProcessingTarget target) =>
      _repository.fetchProcessingUpdate(target);

  @override
  Future<Set<String>> filesHeld(List<FileChecksums> files) =>
      _repository.filesHeld(files);

  /// Closes the Instance client; the repository is unusable afterwards.
  void close() => _close();
}

/// The repository for the current connection; null while disconnected.
final uploadRepositoryProvider = Provider<UploadRepository?>((ref) {
  if (ref.watch(instanceClientProvider) case final client?) {
    return PaperlessAiUploadRepository(client: client);
  }
  if (ref.watch(paperlessNgxClientProvider) case final client?) {
    return PaperlessNgxUploadRepository(client: client);
  }
  return null;
});
