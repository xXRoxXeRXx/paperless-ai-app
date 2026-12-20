import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../credentials/credentials.dart';
import '../upload/upload_file.dart';
import 'cursor_page.dart';
import 'device_trust_store.dart';
import 'instance_error.dart';
import 'instance_response_parser.dart' as parser;
import 'instance_transport.dart';
import 'instance_url.dart';
import 'paperless_ngx_client.dart' show PaperlessNgxClient;

export 'device_trust_store.dart' show InstanceHttpAdapterFactory;
export 'instance_transport.dart'
    show
        InstanceBinary,
        InstanceCancelToken,
        InstanceDownloadedFile,
        InstanceRequestCancelled;

/// The HTTP seam under every Instance client: makes the adapter for a new
/// client, presenting the Account's Client Certificate when it has one.
/// `main` overrides it to trust the device's user-installed CA
/// certificates as well (see [instanceHttpAdapters]); tests override it
/// with a fake Instance.
///
/// A factory, not one adapter: closing a client closes its adapter, so
/// each client needs its own.
final instanceHttpAdapterFactoryProvider = Provider<InstanceHttpAdapterFactory>(
  (ref) => instanceHttpAdapters(const []),
);

/// The only code in the app that talks to a Paperless-AI Instance over
/// the network; [PaperlessNgxClient] does the same for Paperless-ngx. Both
/// speak through an [InstanceTransport], which keeps the rules of ADR 0003
/// and ADR 0004:
///
/// * HTTPS only, or plain HTTP the user allowed (ADR 0004), which goes
///   only to an address in the home network or a VPN (ADR 0009): it
///   takes an [InstanceUrl], which holds nothing else, and never follows
///   redirects (no silent downgrade, no login pages).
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
    ProxyHeaders proxyHeaders = ProxyHeaders.none,
    HttpClientAdapter? httpAdapter,
    Duration timeout = const Duration(seconds: 15),
    void Function(String method, String path, InstanceError error)? onError,
    DateTime Function()? now,
    @visibleForTesting String Function(List<int> bytes)? decodeErrorBytes,
  }) : _transport = InstanceTransport(
         url: url,
         protocol: _PaperlessAiProtocol(apiKey),
         proxyHeaders: proxyHeaders,
         httpAdapter: httpAdapter,
         timeout: timeout,
         onError: onError,
         now: now,
         decodeErrorBytes: decodeErrorBytes,
       );

  /// A client for the Instance and API Key in [credentials].
  InstanceClient.forCredentials(
    Credentials credentials, {
    HttpClientAdapter? httpAdapter,
    void Function(String method, String path, InstanceError error)? onError,
    DateTime Function()? now,
  }) : this(
         url: credentials.url,
         apiKey: credentials.apiKey,
         proxyHeaders: credentials.proxyHeaders,
         httpAdapter: httpAdapter,
         onError: onError,
         now: now,
       );

  final InstanceUrl url;
  final InstanceTransport _transport;

  /// Every [MissingScopeError] and [ForbiddenError] a request ran into,
  /// except those of quiet requests (Capability detection itself). The
  /// Capabilities listen here to re-check what the API Key may do.
  Stream<InstanceError> get permissionErrors => _transport.permissionErrors;

  /// `DELETE` a resource. Accepts any 2xx response (including 204 No Content).
  ///
  /// A [quiet] request does not announce permission errors on
  /// [permissionErrors].
  Future<void> delete(String path, {bool quiet = false}) =>
      _transport.delete(path, quiet: quiet);

  /// `GET` a JSON resource. Returns the decoded body.
  ///
  /// A [quiet] request does not announce permission errors on
  /// [permissionErrors].
  Future<Object?> getJson(
    String path, {
    Map<String, String>? query,
    bool quiet = false,
  }) => _transport.send('GET', path, query: query, quiet: quiet);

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
      _transport.getBinary(path, query: query);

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
  }) => _transport.download(
    'GET',
    path,
    target: target,
    query: query,
    cancelToken: cancelToken,
    onProgress: onProgress,
    receiveTimeout: receiveTimeout,
  );

  /// `POST` a JSON body. Returns the decoded body. See [getJson] for
  /// [quiet].
  Future<Object?> postJson(String path, Object? body, {bool quiet = false}) =>
      _transport.send('POST', path, body: body, quiet: quiet);

  /// `PATCH` a JSON body. Returns the decoded body. See [getJson] for
  /// [quiet].
  Future<Object?> patchJson(String path, Object? body, {bool quiet = false}) =>
      _transport.send('PATCH', path, body: body, quiet: quiet);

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
  }) => _transport.postMultipart(
    path,
    fields: fields,
    files: files,
    headers: headers,
    cancelToken: cancelToken,
    onSendProgress: onSendProgress,
    sendTimeout: sendTimeout,
    receiveTimeout: receiveTimeout,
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
        final response = await _transport.guard(
          () async {
            final response = await _transport.call<ResponseBody>(
              'POST',
              path,
              body: body,
              responseType: ResponseType.stream,
              headers: {'accept': 'text/event-stream'},
              receiveTimeout: eventStreamIdleTimeout,
              cancelToken: cancel,
            );
            if (!parser.isSuccessStatus(response.statusCode ?? 0)) {
              _transport.expectSuccess(
                response,
                await parser.readErrorText(response.data),
              );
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
  void close() => _transport.close();
}

/// The Paperless-AI API on an [InstanceTransport]: the API Key in
/// `x-api-key`, its error codes, and missing scopes as permission errors.
class _PaperlessAiProtocol extends InstanceProtocol {
  const _PaperlessAiProtocol(this._apiKey);

  final String? _apiKey;

  @override
  Map<String, Object?> get headers => {
    'x-api-key': ?_apiKey,
    'accept': 'application/json',
  };

  @override
  InstanceError mapError({
    required int status,
    required Object? json,
    required String? retryAfter,
    required DateTime Function() now,
  }) => parser.mapHttpError(
    status: status,
    json: json,
    retryAfter: retryAfter,
    now: now,
  );

  @override
  bool isPermissionError(InstanceError error) =>
      error is MissingScopeError || error is ForbiddenError;
}
