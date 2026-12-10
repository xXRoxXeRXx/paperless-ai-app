import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'instance_transport.dart';
import 'instance_error.dart';
import 'instance_response_parser.dart';

/// Streams a validated [response] body directly into [target] on disk.
///
/// Removes any partial [target] file when cancelled or when an error occurs
/// mid-stream.
Future<InstanceDownloadedFile> streamResponseToFile({
  required Response<ResponseBody> response,
  required File target,
  required String path,
  String method = 'GET',
  CancelToken? cancelToken,
  void Function(int received, int total)? onProgress,
  void Function(String method, String path, InstanceError error)? onError,
}) async {
  if (cancelToken?.isCancelled ?? false) {
    await response.data?.stream.listen(null).cancel();
    throw const InstanceRequestCancelled();
  }

  final contentType = response.headers
      .value(Headers.contentTypeHeader)
      ?.split(';')
      .first
      .trim();
  final contentLength =
      int.tryParse(response.headers.value(Headers.contentLengthHeader) ?? '') ??
      -1;
  final fileName = parseContentDispositionFileName(
    response.headers.value('content-disposition'),
  );

  final IOSink sink;
  try {
    sink = target.openWrite();
  } catch (_) {
    await response.data?.stream.listen(null).cancel();
    rethrow;
  }
  final completer = Completer<void>();
  var received = 0;
  StreamSubscription<Uint8List>? subscription;

  void finishWithError(Object error, [StackTrace? stack]) {
    if (!completer.isCompleted) {
      completer.completeError(error, stack);
    }
  }

  // Observe sink errors (for example ENOSPC) while chunks are streaming so
  // they do not become unhandled async errors before sink.flush().
  sink.done.catchError((Object error, StackTrace stack) {
    finishWithError(error, stack);
  });

  subscription = response.data!.stream.listen(
    (chunk) {
      if (cancelToken?.isCancelled ?? false) {
        finishWithError(const InstanceRequestCancelled());
        return;
      }
      sink.add(chunk);
      received += chunk.length;
      onProgress?.call(received, contentLength);
    },
    onError: (Object error, StackTrace stack) {
      if (cancelToken?.isCancelled ?? false) {
        finishWithError(const InstanceRequestCancelled(), stack);
      } else {
        final mapped = error is DioException
            ? mapDioException(error)
            : const UnreachableError();
        onError?.call(method, path, mapped);
        finishWithError(mapped, stack);
      }
    },
    onDone: () {
      if (!completer.isCompleted) completer.complete();
    },
    cancelOnError: true,
  );

  cancelToken?.whenCancel.then((_) {
    subscription?.cancel();
    finishWithError(const InstanceRequestCancelled());
  });

  try {
    await completer.future;
    await sink.flush();
    await sink.close();
    return InstanceDownloadedFile(
      file: target,
      contentType: contentType,
      fileName: fileName,
    );
  } catch (_) {
    await subscription.cancel();
    try {
      await sink.close();
    } catch (_) {}
    try {
      if (await target.exists()) await target.delete();
    } catch (_) {}
    rethrow;
  }
}
