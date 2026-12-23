import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../upload/upload_file.dart';
import 'instance_download.dart';
import 'instance_error.dart';
import 'instance_response_parser.dart' as parser;
import 'instance_url.dart';
import 'local_network.dart';
import 'proxy_headers.dart';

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

/// Cancels an in-flight streamed download or multipart upload of an
/// Instance client.
class InstanceCancelToken {
  final CancelToken _dioToken = CancelToken();

  /// The dio token behind it. Only the Instance clients read it.
  CancelToken get dioToken => _dioToken;

  bool get isCancelled => _dioToken.isCancelled;

  void cancel() {
    if (!_dioToken.isCancelled) _dioToken.cancel();
  }
}

/// Thrown when a caller cancels an in-flight request of an Instance client.
class InstanceRequestCancelled implements Exception {
  const InstanceRequestCancelled();
}

/// Sends one request with the protocol's [headers] added. A second call
/// sends a fresh copy of a multipart body.
typedef InstanceSend<T> = Future<Response<T>> Function(
  Map<String, Object?> headers,
);

/// What one Instance Type's API adds to an [InstanceTransport]: the
/// secret's header, how paths and errors look, and how a request is
/// exchanged. Implemented privately by each Instance client.
abstract class InstanceProtocol {
  const InstanceProtocol();

  /// Headers of every request, the secret among them. Headers a request
  /// sets itself win.
  Map<String, Object?> get headers;

  /// [path] as the API expects it, for example with a trailing slash.
  String normalizePath(String path) => path;

  /// Sends a request through [send], with the headers this request needs
  /// (such as an API version), and may send it once more; returns the
  /// answer to use. The default sends it once.
  Future<Response<T>> exchange<T>(InstanceSend<T> send) => send(const {});

  /// The [InstanceError] of a non-2xx [status] with its parsed body
  /// [json] and `Retry-After` header.
  InstanceError mapError({
    required int status,
    required Object? json,
    required String? retryAfter,
    required DateTime Function() now,
  });

  /// Whether [error] makes the Capabilities re-check what the user may do,
  /// announced on [InstanceTransport.permissionErrors].
  bool isPermissionError(InstanceError error);
}

/// The HTTP transport under both Instance clients. Only they use it.
///
/// It owns the rules ADR 0003 sets for every Instance Type, in one place:
/// * HTTPS only, or plain HTTP the user allowed (ADR 0004): it takes an
///   [InstanceUrl], which holds nothing else, and never follows redirects
///   (no silent downgrade, no login pages).
/// * Plain HTTP goes only to an address in the home network or a VPN
///   (ADR 0009): without an [HttpClientAdapter] it uses
///   [localNetworkHttpAdapter]; the adapter factory gives one for plain
///   HTTP too.
/// * The secret goes only in a header, from [InstanceProtocol.headers]. No
///   logging interceptor is installed, so neither headers nor bodies are
///   printed.
/// * The Account's [ProxyHeaders] go with every request (ADR 0005). They
///   never replace a header of the protocol or of the request.
/// * The Account's Client Certificate is presented in every TLS handshake
///   (ADR 0007): the [HttpClientAdapter] carries it, made per Account by
///   `instanceHttpAdapterFactoryProvider`.
/// * Every failure is thrown as an [InstanceError], or
///   [InstanceRequestCancelled] when the caller cancelled; an HTML page
///   instead of a file is [NotPaperlessAiError].
class InstanceTransport {
  InstanceTransport({
    required this.url,
    required this._protocol,
    ProxyHeaders proxyHeaders = ProxyHeaders.none,
    HttpClientAdapter? httpAdapter,
    Duration timeout = const Duration(seconds: 15),
    this._onError,
    DateTime Function()? now,
    String Function(List<int> bytes)? decodeErrorBytes,
  }) : _now = now ?? DateTime.now,
       _decodeErrorBytes = decodeErrorBytes ?? parser.decodeErrorBytes,
       _dio = Dio(
         BaseOptions(
           connectTimeout: timeout,
           receiveTimeout: timeout,
           sendTimeout: timeout,
           followRedirects: false,
           maxRedirects: 0,
           responseType: ResponseType.plain,
           validateStatus: (_) => true,
           headers: {...proxyHeaders.headers, ..._protocol.headers},
         ),
       ) {
    final adapter =
        httpAdapter ?? (url.isPlainHttp ? localNetworkHttpAdapter() : null);
    if (adapter != null) _dio.httpClientAdapter = adapter;
  }

  final InstanceUrl url;
  final InstanceProtocol _protocol;
  final Dio _dio;
  final DateTime Function() _now;
  final String Function(List<int> bytes) _decodeErrorBytes;
  final void Function(String method, String path, InstanceError error)?
  _onError;
  final _permissionErrors = StreamController<InstanceError>.broadcast();

  /// Every error [InstanceProtocol.isPermissionError] picks, except those
  /// of quiet requests.
  Stream<InstanceError> get permissionErrors => _permissionErrors.stream;

  /// Called with every error of a request that is not quiet.
  void Function(String method, String path, InstanceError error)? get onError =>
      _onError;

  /// A JSON request: [body] sent as JSON, the decoded JSON answer
  /// returned. A [quiet] request does not announce its errors; without
  /// [announcePermissionErrors] they reach the error listener only.
  /// [receiveTimeout] is how long to wait for the answer when the usual
  /// timeout is too short.
  Future<Object?> send(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    bool quiet = false,
    bool announcePermissionErrors = true,
    Duration? receiveTimeout,
  }) => guard(
    () async => checkedJson(
      await call<String>(
        method,
        path,
        query: query,
        body: body,
        receiveTimeout: receiveTimeout,
      ),
    ),
    method: method,
    path: path,
    quiet: quiet,
    announcePermissionErrors: announcePermissionErrors,
  );

  /// `DELETE` a resource. Accepts any 2xx answer, with or without a body.
  Future<void> delete(String path, {bool quiet = false}) => guard(
    () async {
      final response = await call<String>('DELETE', path);
      expectSuccess(response, response.data);
    },
    method: 'DELETE',
    path: path,
    quiet: quiet,
  );

  /// `GET` a binary resource. An HTML page instead of a file is
  /// [NotPaperlessAiError].
  Future<InstanceBinary> getBinary(String path, {Map<String, String>? query}) =>
      guard(
        () async {
          final response = await call<List<int>>(
            'GET',
            path,
            query: query,
            responseType: ResponseType.bytes,
            headers: {'accept': '*/*'},
          );
          final data = response.data ?? const <int>[];
          if (!parser.isSuccessStatus(response.statusCode ?? 0)) {
            expectSuccess(response, _decodeErrorBytes(data));
          }
          final contentType = response.headers.value(Headers.contentTypeHeader);
          if (_isHtml(contentType)) throw const NotPaperlessAiError();
          return InstanceBinary(
            bytes: data is Uint8List ? data : Uint8List.fromList(data),
            contentType: contentType?.split(';').first.trim(),
          );
        },
        method: 'GET',
        path: path,
      );

  /// [method] [path] with [query] and a JSON [body], its binary answer
  /// streamed into [target] with [onProgress] (`total` is `-1` without
  /// `Content-Length`). Cancelling [cancelToken] aborts it, removes the
  /// partial [target] and throws [InstanceRequestCancelled]; any other
  /// failure removes it too. An HTML page instead of a file is
  /// [NotPaperlessAiError].
  Future<InstanceDownloadedFile> download(
    String method,
    String path, {
    required File target,
    Map<String, String>? query,
    Object? body,
    InstanceCancelToken? cancelToken,
    void Function(int received, int total)? onProgress,
    Duration receiveTimeout = const Duration(minutes: 5),
  }) async {
    if (cancelToken?.isCancelled ?? false) {
      throw const InstanceRequestCancelled();
    }
    final response = await guard(
      () async {
        final response = await call<ResponseBody>(
          method,
          path,
          query: query,
          body: body,
          responseType: ResponseType.stream,
          headers: {'accept': '*/*'},
          receiveTimeout: receiveTimeout,
          cancelToken: cancelToken?.dioToken,
        );
        if (!parser.isSuccessStatus(response.statusCode ?? 0)) {
          expectSuccess(response, await parser.readErrorText(response.data));
        }
        final contentType = response.headers.value(Headers.contentTypeHeader);
        if (_isHtml(contentType)) {
          await response.data?.stream.listen(null).cancel();
          throw const NotPaperlessAiError();
        }
        return response;
      },
      method: method,
      path: path,
    );
    return streamResponseToFile(
      response: response,
      target: target,
      path: path,
      method: method,
      cancelToken: cancelToken?.dioToken,
      onProgress: onProgress,
      onError: _onError,
    );
  }

  /// `POST` a `multipart/form-data` body: [fields] (a field with several
  /// values is sent once per value) and each of [files] under its field
  /// name, with [headers] added. Returns the decoded JSON answer.
  /// Cancelling [cancelToken] aborts the upload and throws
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
  }) => guard(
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
      final response = await call<String>(
        'POST',
        path,
        body: form,
        headers: headers,
        sendTimeout: sendTimeout,
        receiveTimeout: receiveTimeout,
        cancelToken: cancelToken?.dioToken,
        onSendProgress: onSendProgress,
      );
      return checkedJson(response);
    },
    method: 'POST',
    path: path,
  );

  /// `POST` a JSON [body] and receive a `text/event-stream` answer: its text
  /// as it arrives, in network-sized chunks (multi-byte characters are
  /// never split). [idleTimeout] is how long the Instance may stay silent.
  ///
  /// An error answer before the stream starts is emitted as its
  /// [InstanceError] ([errorOfText] first, for one that is not JSON); so is
  /// a connection failure while streaming. Cancelling the subscription
  /// closes the connection, which stops the Instance from answering
  /// further.
  Stream<String> eventStream(
    String path,
    Object? body, {
    Map<String, Object?>? headers,
    required Duration idleTimeout,
    InstanceError? Function(int status, String text)? errorOfText,
  }) {
    final cancel = CancelToken();
    // Set when the listener stops, as opposed to the client cancelling
    // [cancel] itself to close an answer it rejects.
    var stopped = false;
    StreamSubscription<String>? subscription;
    late final StreamController<String> out;

    Future<void> start() async {
      try {
        final response = await guard(
          () async {
            final response = await call<ResponseBody>(
              'POST',
              path,
              body: body,
              responseType: ResponseType.stream,
              headers: headers,
              receiveTimeout: idleTimeout,
              cancelToken: cancel,
            );
            final status = response.statusCode ?? 0;
            if (!parser.isSuccessStatus(status)) {
              final text = await parser.readErrorText(response.data);
              if (text != null) {
                if (errorOfText?.call(status, text) case final error?) {
                  throw error;
                }
              }
              expectSuccess(response, text);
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
                      ? parser.mapDioException(e)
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

  /// Releases the connection pool.
  void close() {
    _dio.close(force: true);
    _permissionErrors.close();
  }

  /// Runs [request]; unless it is [quiet], reports an [InstanceError] to
  /// the error listener and, with [announcePermissionErrors], a permission
  /// error on [permissionErrors].
  Future<T> guard<T>(
    Future<T> Function() request, {
    required String method,
    required String path,
    bool quiet = false,
    bool announcePermissionErrors = true,
  }) async {
    try {
      return await request();
    } on InstanceError catch (e) {
      if (!quiet) _onError?.call(method, path, e);
      if (!quiet &&
          announcePermissionErrors &&
          _protocol.isPermissionError(e) &&
          !_permissionErrors.isClosed) {
        _permissionErrors.add(e);
      }
      rethrow;
    }
  }

  /// The decoded JSON of a 2xx [response]; throws the matching
  /// [InstanceError] otherwise, or [NotPaperlessAiError] for non-JSON.
  Object? checkedJson(Response<String> response) {
    expectSuccess(response, response.data);
    final contentType = response.headers.value(Headers.contentTypeHeader);
    if (!(contentType?.contains('json') ?? false)) {
      throw const NotPaperlessAiError();
    }
    return parser.parseJsonBody(contentType, response.data);
  }

  /// Throws the [InstanceError] of a non-2xx [response] with body [text].
  void expectSuccess(Response<Object?> response, String? text) {
    final status = response.statusCode ?? 0;
    if (parser.isSuccessStatus(status)) return;
    if (_isHtml(response.headers.value(Headers.contentTypeHeader)) &&
        parser.isClientCertificateRefusal(status, text)) {
      throw const ClientCertificateRequiredError(cause: 'HTTP 400 from nginx');
    }
    throw _protocol.mapError(
      status: status,
      json: parser.parseJsonBody(
        response.headers.value(Headers.contentTypeHeader),
        text,
      ),
      retryAfter: response.headers.value('retry-after'),
      now: _now,
    );
  }

  /// Sends one request through [InstanceProtocol.exchange]; a transport
  /// failure becomes an [InstanceError], a cancellation
  /// [InstanceRequestCancelled]. A [body] goes as JSON unless
  /// [contentType] says otherwise, such as
  /// `application/x-www-form-urlencoded` for a [Map] sent as a form.
  Future<Response<T>> call<T>(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    String? contentType,
    ResponseType? responseType,
    Map<String, Object?>? headers,
    Duration? sendTimeout,
    Duration? receiveTimeout,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
  }) async {
    final uri = url.resolve(_protocol.normalizePath(path), query);
    var sends = 0;
    Future<Response<T>> send(Map<String, Object?> protocolHeaders) {
      // A multipart body can be read only once: send a fresh copy again.
      final data = sends++ > 0 && body is FormData ? body.clone() : body;
      return _dio.requestUri<T>(
        uri,
        data: data,
        cancelToken: cancelToken,
        onSendProgress: onSendProgress,
        options: Options(
          method: method,
          // Dio sets the multipart boundary itself.
          contentType: body == null || body is FormData
              ? null
              : contentType ?? Headers.jsonContentType,
          responseType: responseType,
          headers: {...protocolHeaders, ...?headers},
          sendTimeout: sendTimeout,
          receiveTimeout: receiveTimeout,
        ),
      );
    }

    try {
      return await _protocol.exchange(send);
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) {
        throw const InstanceRequestCancelled();
      }
      throw parser.mapDioException(e);
    }
  }

  static bool _isHtml(String? contentType) =>
      contentType?.contains('text/html') ?? false;
}
