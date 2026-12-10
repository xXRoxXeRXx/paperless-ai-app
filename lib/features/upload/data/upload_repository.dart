import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/instance_client.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/processing_status.dart';
import '../../../core/upload/upload_file.dart';
import 'paperless_ai/paperless_ai_upload_repository.dart';
import 'paperless_ngx/paperless_ngx_upload_repository.dart';

export '../../../core/instance/instance_client.dart'
    show InstanceCancelToken, InstanceRequestCancelled;
export '../../../core/instance/processing_status.dart' show ProcessingStatus;
export '../../../core/upload/upload_file.dart';

/// What the Instance did with one uploaded file.
sealed class UploadResult {
  const UploadResult();
}

/// Stored as a new Document in the Built-in Archive; it is processed
/// afterwards (see its Processing Status).
class UploadStored extends UploadResult {
  const UploadStored(this.documentId);
  final int documentId;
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
  const UploadForwarded({this.taskId});

  /// The UUID of the Paperless-ngx task that consumes the file, whose
  /// Processing Status [UploadRepository.fetchTaskStatus] reads; null in
  /// Companion Mode.
  final String? taskId;
}

/// How processing of an upload ended, read from a task.
class ProcessingUpdate {
  const ProcessingUpdate(this.status, {this.documentId});

  final ProcessingStatus status;

  /// The Document it was stored as, when the Instance names it.
  final int? documentId;
}

/// Adds Documents to the Instance and reads their Processing Status. One
/// implementation per Instance Type.
abstract interface class UploadRepository {
  /// Uploads one [file]. A retry of the same file with the same
  /// [idempotencyKey] never creates a second Document where the Instance
  /// supports it.
  ///
  /// [onProgress] gets the share sent so far, from 0 to 1. Cancelling
  /// [cancelToken] aborts the request and throws [InstanceRequestCancelled].
  /// Throws an [InstanceError] when the request fails.
  Future<UploadResult> upload(
    UploadFile file, {
    required String idempotencyKey,
    InstanceCancelToken? cancelToken,
    void Function(double sent)? onProgress,
  });

  /// The Processing Status of Document [documentId]; null while it is
  /// still pending.
  Future<ProcessingStatus?> fetchStatus(int documentId);

  /// How the task [taskId] of an [UploadForwarded] upload ended; null while
  /// it is still pending.
  Future<ProcessingUpdate?> fetchTaskStatus(String taskId);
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
