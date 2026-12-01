import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/instance_client.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/processing_status.dart';
import '../../../core/upload/upload_file.dart';

export '../../../core/instance/instance_client.dart'
    show InstanceCancelToken, InstanceRequestCancelled;
export '../../../core/instance/processing_status.dart' show ProcessingStatus;
export '../../../core/upload/upload_file.dart';

/// What the Instance did with one uploaded file.
sealed class UploadResult {
  const UploadResult();

  /// Parses one entry of the upload answer's `results`; null when it is
  /// none of the known results.
  static UploadResult? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = switch (json['documentId'] ?? json['document_id']) {
      final int id => id,
      _ => null,
    };
    final message = switch (json['error'] ?? json['reason']) {
      final String m when m.isNotEmpty => m,
      _ => null,
    };
    return switch (json['status']) {
      'stored' when id != null => UploadStored(id),
      'duplicate' => UploadDuplicate(id),
      'rejected' => UploadRejected(message),
      'failed' => UploadFailed(message),
      'forwarded' => const UploadForwarded(),
      _ => null,
    };
  }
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

/// Companion Mode: handed on to Paperless-ngx, which processes it on its
/// own. There is nothing to follow.
class UploadForwarded extends UploadResult {
  const UploadForwarded();
}

/// Adds Documents to the Instance and reads their Processing Status.
class UploadRepository {
  UploadRepository({required this._client});

  final InstanceClient _client;

  /// `POST /api/documents/upload` with one [file] (multipart field `file`).
  /// Sends [idempotencyKey] as `Idempotency-Key`: a retry of the same file
  /// with the same key never creates a second Document.
  ///
  /// [onProgress] gets the share sent so far, from 0 to 1. Cancelling
  /// [cancelToken] aborts the request and throws [InstanceRequestCancelled].
  /// Throws an [InstanceError] when the request fails.
  Future<UploadResult> upload(
    UploadFile file, {
    required String idempotencyKey,
    InstanceCancelToken? cancelToken,
    void Function(double sent)? onProgress,
  }) async {
    final json = await _client.postMultipart(
      '/api/documents/upload',
      files: [('file', file)],
      headers: {'Idempotency-Key': idempotencyKey},
      cancelToken: cancelToken,
      onSendProgress: onProgress == null
          ? null
          : (sent, total) => onProgress(total <= 0 ? 0 : sent / total),
    );
    final results = json is Map ? json['results'] : null;
    final result = results is List && results.isNotEmpty
        ? UploadResult.tryParse(results.first)
        : null;
    if (result == null) throw const NotPaperlessAiError();
    return result;
  }

  /// The Processing Status of Document [documentId] from
  /// `GET /api/documents/<id>`; null while it is still pending.
  Future<ProcessingStatus?> fetchStatus(int documentId) async {
    final json = await _client.getJson('/api/documents/$documentId');
    if (json is! Map || json['id'] is! int) throw const NotPaperlessAiError();
    return ProcessingStatus.tryParse(json['status']);
  }
}

/// The repository for the current connection; null while disconnected.
final uploadRepositoryProvider = Provider<UploadRepository?>((ref) {
  final client = ref.watch(instanceClientProvider);
  if (client == null) return null;
  return UploadRepository(client: client);
});
