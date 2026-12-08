import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../credentials/credentials.dart';
import '../upload/upload_file.dart';
import 'cursor_page.dart';
import 'instance_error.dart';
import 'instance_url.dart';

/// A file the Instance sent (a thumbnail or a Document file).
class InstanceBinary {
  const InstanceBinary({required this.bytes, this.contentType});

  final Uint8List bytes;

  /// The `Content-Type` the Instance sent, for example `image/png` or
  /// `application/pdf`. Null when it sent none.
  final String? contentType;
}

/// A binary response streamed directly to [file] on disk.
class InstanceDownloadedFile {
  const InstanceDownloadedFile({
    required this.file,
    this.contentType,
    this.fileName,
  });

  final File file;

  /// The `Content-Type` header without parameters, for example
  /// `application/zip`.
  final String? contentType;

  /// The filename from `Content-Disposition`, if present.
  final String? fileName;
}

/// Cancels an in-flight streamed download or multipart upload on [InstanceClient].
class InstanceCancelToken {
  final CancelToken _dioToken = CancelToken();

  bool get isCancelled => _dioToken.isCancelled;

  void cancel() {
    if (!_dioToken.isCancelled) _dioToken.cancel();
  }
}

/// Thrown when a caller cancels an in-flight [InstanceClient] request.
class InstanceRequestCancelled implements Exception {
  const InstanceRequestCancelled();
}

/// The HTTP seam under every [InstanceClient]. Null means dio's real
/// network adapter; tests override it with a fake Instance.
final instanceHttpAdapterProvider = Provider<HttpClientAdapter?>((ref) => null);

/// The only code in the app that talks to an Instance over the network.
///
/// * HTTPS only: it takes an [InstanceUrl], which cannot hold `http://`,
///   and never follows redirects (no silent downgrade, no login pages).
/// * The API Key goes in the `x-api-key` header of every request and
///   nowhere else. No logging interceptor is installed, so neither headers
///   nor bodies are printed.
/// * Every failure is thrown as an [InstanceError].
///
/// [httpAdapter] is the HTTP seam: tests pass a fake Instance there.
class InstanceClient {
  InstanceClient({
    required this.url,
    String? apiKey,
    HttpClientAdapter? httpAdapter,
    Duration timeout = const Duration(seconds: 15),
    this._onError,
    DateTime Function()? now,
    @visibleForTesting String Function(List<int> bytes)? decodeErrorBytes,
  }) : _now = now ?? DateTime.now,
       _decodeErrorBytes = decodeErrorBytes ?? _defaultDecodeErrorBytes,
       _dio = Dio(
         BaseOptions(
           connectTimeout: timeout,
           receiveTimeout: timeout,
           sendTimeout: timeout,
           followRedirects: false,
           maxRedirects: 0,
           responseType: ResponseType.plain,
           validateStatus: (_) => true,
           headers: {'x-api-key': ?apiKey, 'accept': 'application/json'},
         ),
       ) {
    if (httpAdapter != null) _dio.httpClientAdapter = httpAdapter;
  }

  /// A client for the Instance and API Key in [credentials].
  InstanceClient.forCredentials(
    Credentials credentials, {
    HttpClientAdapter? httpAdapter,
    void Function(String method, String path, InstanceError error)? onError,
    DateTime Function()? now,
  }) : this(
         url: credentials.url,
         apiKey: credentials.apiKey,
         httpAdapter: httpAdapter,
         onError: onError,
         now: now,
       );

  final InstanceUrl url;
  final Dio _dio;
  final DateTime Function() _now;
  final String Function(List<int> bytes) _decodeErrorBytes;
  final void Function(String method, String path, InstanceError error)?
  _onError;
  final _permissionErrors = StreamController<InstanceError>.broadcast();

  /// Every [MissingScopeError] and [ForbiddenError] a request ran into,
  /// except those of quiet requests (Capability detection itself). The
  /// Capabilities listen here to re-check what the API Key may do.
  Stream<InstanceError> get permissionErrors => _permissionErrors.stream;

  /// `DELETE` a resource. Accepts any 2xx response (including 204 No Content).
  ///
  /// A [quiet] request does not announce permission errors on
  /// [permissionErrors].
  Future<void> delete(String path, {bool quiet = false}) => _guard(
    () async {
      final response = await _call<String>('DELETE', path);
      _expectSuccess(response, response.data);
    },
    method: 'DELETE',
    path: path,
    quiet: quiet,
  );

  /// `GET` a JSON resource. Returns the decoded body.
  ///
  /// A [quiet] request does not announce permission errors on
  /// [permissionErrors].
  Future<Object?> getJson(
    String path, {
    Map<String, String>? query,
    bool quiet = false,
  }) => _send('GET', path, query: query, quiet: quiet);

  /// `GET` one page of a cursor-paged list such as `/api/documents`.
  ///
  /// Always sends [limit] (without it the Instance falls back to its legacy
  /// page mode) and, after the first page, the [cursor] from the previous
  /// page's [CursorPage.nextCursor]. Keep [query] (filters, sort) the same
  /// for every page: the Instance rejects a cursor from another sort with
  /// [BadRequestError] `invalid_cursor`.
  ///
  /// [parseItem] turns one entry of `results` into a [T]; entries it
  /// returns null for are left out. Throws [NotPaperlessAiError] when the
  /// answer is not a list page.
  Future<CursorPage<T>> getPage<T>(
    String path, {
    required T? Function(Object? json) parseItem,
    String? cursor,
    int limit = 25,
    Map<String, String> query = const {},
  }) async {
    final json = await getJson(
      path,
      query: {...query, 'limit': '$limit', 'cursor': ?cursor},
    );
    if (json is! Map || json['results'] is! List) {
      throw const NotPaperlessAiError();
    }
    final next = json['nextCursor'];
    final count = json['count'];
    return CursorPage(
      items: [for (final item in json['results'] as List) ?parseItem(item)],
      nextCursor: next is String && next.isNotEmpty ? next : null,
      count: count is int ? count : null,
    );
  }

  /// `GET` a binary resource such as `/api/documents/42/thumb` or
  /// `/api/documents/42/file`.
  ///
  /// Like every request, it authenticates with the `x-api-key` header
  /// only: the key never goes into the URL, so it cannot leak through an
  /// image URL, a cache key or a log. Errors are mapped the same way as for
  /// JSON requests; an HTML page instead of a file is
  /// [NotPaperlessAiError].
  Future<InstanceBinary> getBinary(String path, {Map<String, String>? query}) =>
      _guard(
        () async {
          final response = await _call<List<int>>(
            'GET',
            path,
            query: query,
            responseType: ResponseType.bytes,
            headers: {'accept': '*/*'},
          );
          final data = response.data ?? const <int>[];
          if (!_isSuccess(response.statusCode ?? 0)) {
            _expectSuccess(response, _decodeErrorBytes(data));
          }
          final contentType = response.headers.value(Headers.contentTypeHeader);
          if (contentType?.contains('text/html') ?? false) {
            throw const NotPaperlessAiError();
          }
          return InstanceBinary(
            bytes: data is Uint8List ? data : Uint8List.fromList(data),
            contentType: contentType?.split(';').first.trim(),
          );
        },
        method: 'GET',
        path: path,
      );

  /// `GET` a binary resource and stream it directly into [target] on disk,
  /// avoiding loading large archives into memory.
  ///
  /// [onProgress] receives `(receivedBytes, totalBytes)` as chunks arrive;
  /// `totalBytes` is `-1` when the Instance omits `Content-Length`.
  ///
  /// Cancelling [cancelToken] aborts the stream, removes any partial [target],
  /// and throws [InstanceRequestCancelled]. Any other failure removes the
  /// partial [target] and throws the matching [InstanceError].
  Future<InstanceDownloadedFile> downloadStream(
    String path, {
    required File target,
    Map<String, String>? query,
    InstanceCancelToken? cancelToken,
    void Function(int received, int total)? onProgress,
    Duration receiveTimeout = const Duration(minutes: 5),
  }) async {
    if (cancelToken?.isCancelled ?? false) {
      throw const InstanceRequestCancelled();
    }
    final response = await _guard(
      () async {
        final response = await _call<ResponseBody>(
          'GET',
          path,
          query: query,
          responseType: ResponseType.stream,
          headers: {'accept': '*/*'},
          receiveTimeout: receiveTimeout,
          cancelToken: cancelToken?._dioToken,
        );
        if (!_isSuccess(response.statusCode ?? 0)) {
          _expectSuccess(response, await _readErrorText(response.data));
        }
        final contentType = response.headers.value(Headers.contentTypeHeader);
        if (contentType?.contains('text/html') ?? false) {
          await response.data?.stream.listen(null).cancel();
          throw const NotPaperlessAiError();
        }
        return response;
      },
      method: 'GET',
      path: path,
    );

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
        int.tryParse(
          response.headers.value(Headers.contentLengthHeader) ?? '',
        ) ??
        -1;
    final fileName = _parseContentDispositionFileName(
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
              ? _mapException(error)
              : const UnreachableError();
          _onError?.call('GET', path, mapped);
          finishWithError(mapped, stack);
        }
      },
      onDone: () {
        if (!completer.isCompleted) completer.complete();
      },
      cancelOnError: true,
    );

    cancelToken?._dioToken.whenCancel.then((_) {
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

  static String? _parseContentDispositionFileName(String? header) {
    if (header == null || header.isEmpty) return null;
    final utf8Match = RegExp(
      r"filename\*\s*=\s*UTF-8''([^;\r\n]+)",
      caseSensitive: false,
    ).firstMatch(header);
    if (utf8Match != null) {
      try {
        return Uri.decodeComponent(utf8Match.group(1)!.trim());
      } on ArgumentError {
        // Fall back to plain filename parameter.
      }
    }
    final quotedMatch = RegExp(
      r'filename\s*=\s*"([^"]+)"',
      caseSensitive: false,
    ).firstMatch(header);
    if (quotedMatch != null) return quotedMatch.group(1)!.trim();
    final bareMatch = RegExp(
      r'filename\s*=\s*([^;\r\n]+)',
      caseSensitive: false,
    ).firstMatch(header);
    return bareMatch?.group(1)?.trim();
  }

  /// `POST` a JSON body. Returns the decoded body. See [getJson] for
  /// [quiet].
  Future<Object?> postJson(String path, Object? body, {bool quiet = false}) =>
      _send('POST', path, body: body, quiet: quiet);

  /// `PATCH` a JSON body. Returns the decoded body. See [getJson] for
  /// [quiet].
  Future<Object?> patchJson(String path, Object? body, {bool quiet = false}) =>
      _send('PATCH', path, body: body, quiet: quiet);

  /// `POST` a `multipart/form-data` body: [fields] (a field with several
  /// values is sent once per value) and each of [files] under its field
  /// name. Returns the decoded JSON answer.
  ///
  /// [headers] are added to the request, for example an
  /// `Idempotency-Key`. [onSendProgress] reports the bytes sent so far
  /// and the total. Cancelling [cancelToken] aborts the upload and throws
  /// [InstanceRequestCancelled].
  Future<Object?> postMultipart(
    String path, {
    Map<String, List<String>> fields = const {},
    required List<(String field, UploadFile file)> files,
    Map<String, String> headers = const {},
    InstanceCancelToken? cancelToken,
    void Function(int sent, int total)? onSendProgress,
    Duration sendTimeout = const Duration(minutes: 5),
    Duration receiveTimeout = const Duration(minutes: 5),
  }) => _guard(
    () async {
      if (cancelToken?.isCancelled ?? false) {
        throw const InstanceRequestCancelled();
      }
      final form = FormData();
      for (final MapEntry(:key, :value) in fields.entries) {
        for (final v in value) {
          form.fields.add(MapEntry(key, v));
        }
      }
      for (final (field, file) in files) {
        form.files.add(
          MapEntry(
            field,
            MultipartFile.fromStream(
              file.openRead,
              file.length,
              filename: file.name,
              contentType: DioMediaType.parse(file.mimeType),
            ),
          ),
        );
      }
      final response = await _call<String>(
        'POST',
        path,
        body: form,
        headers: headers,
        sendTimeout: sendTimeout,
        receiveTimeout: receiveTimeout,
        cancelToken: cancelToken?._dioToken,
        onSendProgress: onSendProgress,
      );
      return _checkedJson(response);
    },
    method: 'POST',
    path: path,
  );

  /// How long a streamed answer may stay silent before it counts as
  /// timed out. The Instance sends a keep-alive comment every 15 seconds,
  /// so this is well above that.
  static const eventStreamIdleTimeout = Duration(seconds: 60);

  /// `POST` a JSON body and receive a server-sent event stream, such as a
  /// chat answer. Emits the response text as it arrives, in network-sized
  /// chunks (multi-byte characters are never split).
  ///
  /// An error answer before the stream starts (rate limit, missing scope,
  /// chat switched off) is emitted as its [InstanceError], like for
  /// [postJson]; so is a connection failure while streaming. Cancelling the
  /// subscription closes the connection, which stops the Instance from
  /// answering further.
  Stream<String> postEventStream(String path, Object? body) {
    final cancel = CancelToken();
    // Set when the listener stops, as opposed to the client cancelling
    // [cancel] itself to close an answer it rejects.
    var stopped = false;
    StreamSubscription<String>? subscription;
    late final StreamController<String> out;

    Future<void> start() async {
      try {
        final response = await _guard(
          () async {
            final response = await _call<ResponseBody>(
              'POST',
              path,
              body: body,
              responseType: ResponseType.stream,
              headers: {'accept': 'text/event-stream'},
              receiveTimeout: eventStreamIdleTimeout,
              cancelToken: cancel,
            );
            if (!_isSuccess(response.statusCode ?? 0)) {
              _expectSuccess(response, await _readErrorText(response.data));
            }
            final contentType = response.headers.value(
              Headers.contentTypeHeader,
            );
            if (!(contentType?.contains('text/event-stream') ?? false)) {
              // Close the connection: the answer is never read.
              cancel.cancel();
              throw const NotPaperlessAiError();
            }
            return response;
          },
          method: 'POST',
          path: path,
        );
        if (stopped) {
          // Stopped while waiting for the answer: close it unread.
          await response.data?.stream.listen(null).cancel();
          await out.close();
          return;
        }
        subscription = utf8.decoder
            .bind(response.data!.stream)
            .listen(
              out.add,
              onError: (Object e, StackTrace s) {
                out.addError(
                  e is DioException
                      ? _mapException(e)
                      : const UnreachableError(),
                  s,
                );
                // cancelOnError ends the subscription without onDone.
                out.close();
              },
              onDone: out.close,
              cancelOnError: true,
            );
      } on Object catch (e, s) {
        if (!stopped) out.addError(e, s);
        await out.close();
      }
    }

    out = StreamController<String>(
      onListen: start,
      onPause: () => subscription?.pause(),
      onResume: () => subscription?.resume(),
      onCancel: () async {
        stopped = true;
        cancel.cancel();
        await subscription?.cancel();
      },
    );
    return out.stream;
  }

  /// Maximum bytes decoded from a non-2xx error body when reading raw binary
  /// or streamed responses, so an oversized error payload cannot exhaust memory.
  static const _maxErrorBodyBytes = 64 * 1024;

  static String _defaultDecodeErrorBytes(List<int> data) {
    final slice = data.length <= _maxErrorBodyBytes
        ? data
        : data is Uint8List
        ? Uint8List.sublistView(data, 0, _maxErrorBodyBytes)
        : data.sublist(0, _maxErrorBodyBytes);
    return utf8.decode(slice, allowMalformed: true);
  }

  static Future<String?> _readErrorText(ResponseBody? body) async {
    if (body == null) return null;
    final buffer = BytesBuilder(copy: false);
    await for (final chunk in body.stream) {
      final remaining = _maxErrorBodyBytes - buffer.length;
      if (chunk.length <= remaining) {
        buffer.add(chunk);
      } else {
        buffer.add(Uint8List.sublistView(chunk, 0, remaining));
        break;
      }
      if (buffer.length >= _maxErrorBodyBytes) break;
    }
    return utf8.decode(buffer.takeBytes(), allowMalformed: true);
  }

  /// Releases the connection pool.
  void close() {
    _dio.close(force: true);
    _permissionErrors.close();
  }

  Future<Object?> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    bool quiet = false,
  }) => _guard(
    () => _request(method, path, query: query, body: body),
    method: method,
    path: path,
    quiet: quiet,
  );

  /// Runs [request] and announces permission errors on [permissionErrors]
  /// unless the request is [quiet].
  Future<T> _guard<T>(
    Future<T> Function() request, {
    required String method,
    required String path,
    bool quiet = false,
  }) async {
    try {
      return await request();
    } on InstanceError catch (e) {
      if (!quiet) {
        _onError?.call(method, path, e);
      }
      final isPermissionError = e is MissingScopeError || e is ForbiddenError;
      if (isPermissionError && !quiet && !_permissionErrors.isClosed) {
        _permissionErrors.add(e);
      }
      rethrow;
    }
  }

  Future<Object?> _request(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
  }) async {
    final response = await _call<String>(
      method,
      path,
      query: query,
      body: body,
    );
    return _checkedJson(response);
  }

  /// The decoded JSON of a 2xx [response]; throws the matching
  /// [InstanceError] otherwise, or [NotPaperlessAiError] for non-JSON.
  Object? _checkedJson(Response<String> response) {
    _expectSuccess(response, response.data);
    final contentType = response.headers.value(Headers.contentTypeHeader);
    if (!(contentType?.contains('json') ?? false)) {
      throw const NotPaperlessAiError();
    }
    return _jsonBody(contentType, response.data);
  }

  /// Sends one request; a transport failure becomes an [InstanceError].
  Future<Response<T>> _call<T>(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    ResponseType? responseType,
    Map<String, Object?>? headers,
    Duration? sendTimeout,
    Duration? receiveTimeout,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
  }) async {
    try {
      return await _dio.requestUri<T>(
        url.resolve(path, query),
        data: body,
        cancelToken: cancelToken,
        onSendProgress: onSendProgress,
        options: Options(
          method: method,
          // Dio sets the multipart boundary itself.
          contentType: body == null || body is FormData
              ? null
              : Headers.jsonContentType,
          responseType: responseType,
          headers: headers,
          sendTimeout: sendTimeout,
          receiveTimeout: receiveTimeout,
        ),
      );
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) {
        throw const InstanceRequestCancelled();
      }
      throw _mapException(e);
    }
  }

  static bool _isSuccess(int status) => status >= 200 && status < 300;

  /// Throws the matching [InstanceError] unless [response] has a 2xx
  /// status. [text] is the body as text, read for the error details.
  void _expectSuccess(Response<Object?> response, String? text) {
    final status = response.statusCode ?? 0;
    if (_isSuccess(status)) return;
    _throwFor(
      status: status,
      json: _jsonBody(response.headers.value(Headers.contentTypeHeader), text),
      retryAfter: response.headers.value('retry-after'),
    );
  }

  static InstanceError _mapException(DioException e) {
    final cause = e.error;
    if (cause is HandshakeException || cause is TlsException) {
      return const CertificateError();
    }
    return switch (e.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout => const TimeoutError(),
      DioExceptionType.badCertificate => const CertificateError(),
      _ => const UnreachableError(),
    };
  }

  /// The decoded body when it is JSON, otherwise null.
  static Object? _jsonBody(String? contentType, String? data) {
    final isJson = contentType?.contains('json') ?? false;
    if (!isJson || data == null || data.isEmpty) return null;
    try {
      return jsonDecode(data);
    } on FormatException {
      return null;
    }
  }

  /// Throws the [InstanceError] for a non-2xx answer.
  Never _throwFor({
    required int status,
    required Object? json,
    required String? retryAfter,
  }) {
    final code = json is Map ? json['code'] as String? : null;
    if (status >= 300 && status < 400) throw const NotPaperlessAiError();
    if (status >= 500) throw InternalError(statusCode: status);
    throw switch (status) {
      401 => UnauthorizedError(code: code),
      403 when code == 'scope_missing' => MissingScopeError(
        scope: _scopeFrom(json),
      ),
      403 => ForbiddenError(code: code),
      404 => NotFoundError(code: code),
      409 => ConflictError(code: code),
      429 => RateLimitedError(retryAfter: _retryAfter(retryAfter)),
      _ => BadRequestError(statusCode: status, code: code),
    };
  }

  /// The scope only appears in the message: `... the "read" scope`.
  static ApiKeyScope? _scopeFrom(Object? json) {
    final message = json is Map ? json['error'] : null;
    if (message is! String) return null;
    return ApiKeyScope.tryParse(
      RegExp(r'"([a-z]+)" scope').firstMatch(message)?.group(1),
    );
  }

  Duration? _retryAfter(String? header) {
    final seconds = int.tryParse(header?.trim() ?? '');
    if (seconds != null) return Duration(seconds: seconds < 1 ? 1 : seconds);
    if (header == null) return null;
    try {
      final at = HttpDate.parse(header);
      final wait = at.difference(_now());
      return wait.isNegative ? const Duration(seconds: 1) : wait;
    } on FormatException {
      return null;
    } on HttpException {
      return null;
    }
  }
}
