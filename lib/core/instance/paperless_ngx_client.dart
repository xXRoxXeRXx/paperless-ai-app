import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../credentials/credentials.dart';
import '../upload/upload_file.dart';
import 'cursor_page.dart';
import 'instance_client.dart' show InstanceClient;
import 'instance_error.dart';
import 'instance_transport.dart';
import 'instance_url.dart';
import 'paperless_ngx_errors.dart';

export 'paperless_ngx_errors.dart'
    show
        paperlessNgxAiDisabledMessage,
        paperlessNgxApiVersion,
        paperlessNgxMinimumVersion,
        paperlessNgxNewestApiVersion;

/// The only code in the app that talks to a Paperless-ngx Instance over
/// the network; [InstanceClient] does the same for Paperless-AI.
///
/// It speaks through an [InstanceTransport], which keeps the same rules
/// (ADR 0003):
/// * HTTPS only (or local HTTP the user allowed, ADR 0004, only to an
///   address in the home network or a VPN, ADR 0009), through an
///   [InstanceUrl], and redirects are never
///   followed. Every path ends with a trailing slash, because Django
///   redirects a path without one.
/// * The API Token goes in the `Authorization: Token …` header and
///   nowhere else. No logging interceptor is installed.
/// * Every JSON request pins an API version in `Accept`: the newest the
///   app speaks ([paperlessNgxNewestApiVersion]) once the Instance names
///   it in `X-Api-Version`, else [paperlessNgxApiVersion]. An Instance
///   that refuses the version sent (406) is asked once more with the
///   other one; refusing both is [UnsupportedPaperlessNgxVersionError].
///   Callers read both versions' answers.
/// * Every failure is thrown as an [InstanceError].
///
/// [httpAdapter] is the HTTP seam: tests pass a fake Paperless-ngx there.
class PaperlessNgxClient {
  PaperlessNgxClient({
    required this.url,
    String? token,
    ProxyHeaders proxyHeaders = ProxyHeaders.none,
    HttpClientAdapter? httpAdapter,
    Duration timeout = const Duration(seconds: 15),
    void Function(String method, String path, InstanceError error)? onError,
    DateTime Function()? now,
  }) : _protocol = _PaperlessNgxProtocol(token) {
    _transport = InstanceTransport(
      url: url,
      protocol: _protocol,
      proxyHeaders: proxyHeaders,
      httpAdapter: httpAdapter,
      timeout: timeout,
      onError: onError,
      now: now,
    );
  }

  /// A client for the Instance and API Token in [credentials].
  PaperlessNgxClient.forCredentials(
    Credentials credentials, {
    HttpClientAdapter? httpAdapter,
    void Function(String method, String path, InstanceError error)? onError,
    DateTime Function()? now,
  }) : this(
         url: credentials.url,
         token: credentials.apiKey,
         proxyHeaders: credentials.proxyHeaders,
         httpAdapter: httpAdapter,
         onError: onError,
         now: now,
       );

  /// The `Accept` header of JSON requests in API [version].
  static String jsonAccept([int version = paperlessNgxApiVersion]) =>
      'application/json; version=$version';

  /// The API version JSON requests pin now: [paperlessNgxApiVersion] until
  /// the Instance tells it offers [paperlessNgxNewestApiVersion].
  int get apiVersion => _protocol.apiVersion;

  final InstanceUrl url;
  final _PaperlessNgxProtocol _protocol;
  late final InstanceTransport _transport;

  /// The Paperless-ngx release the Instance last sent in its `X-Version`
  /// header, such as `2.20.0`; null before any answer carried it.
  String? get instanceVersion => _protocol.instanceVersion;

  /// Every [ForbiddenError], and every refusal because AI is switched off, a
  /// request ran into, except those of quiet requests. The Capabilities listen here to re-check what the user may
  /// do.
  Stream<InstanceError> get permissionErrors => _transport.permissionErrors;

  /// `GET` a JSON resource. Returns the decoded body.
  ///
  /// A [quiet] request does not announce permission errors on
  /// [permissionErrors], nor does it log its errors. Without
  /// [announcePermissionErrors] they are still logged.
  Future<Object?> getJson(
    String path, {
    Map<String, String>? query,
    bool quiet = false,
    bool announcePermissionErrors = true,
  }) => _transport.send(
    'GET',
    path,
    query: query,
    quiet: quiet,
    announcePermissionErrors: announcePermissionErrors,
  );

  /// The largest `page_size` Paperless-ngx accepts.
  static const maxPageSize = 100000;

  /// `GET` one page of a page-numbered list such as `/api/documents/`.
  ///
  /// Sends [limit] as `page_size` and, after the first page, the page
  /// number from the previous page's [CursorPage.nextCursor] as `page`.
  /// Keep [query] (filters, ordering) the same for every page.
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
    bool quiet = false,
  }) async {
    final page = cursor == null ? 1 : int.tryParse(cursor) ?? 1;
    final json = await getJson(
      path,
      query: {...query, 'page_size': '$limit', if (page > 1) 'page': '$page'},
      quiet: quiet,
    );
    if (json is! Map || json['results'] is! List) {
      throw const NotPaperlessAiError();
    }
    final next = json['next'];
    final count = json['count'];
    return CursorPage(
      items: [for (final item in json['results'] as List) ?parseItem(item)],
      nextCursor: next is String && next.isNotEmpty ? '${page + 1}' : null,
      count: count is int ? count : null,
    );
  }

  /// Every entry of a page-numbered list such as `/api/tags/`, reading
  /// page after page of [pageSize] until the last one. See [getPage].
  ///
  /// By default the page is as large as Paperless-ngx allows
  /// ([maxPageSize]), so a list comes in one answer: every page costs the
  /// Instance about as much as the whole list, such as `/api/tags/` with
  /// its document counts.
  Future<List<T>> getAllPages<T>(
    String path, {
    required T? Function(Object? json) parseItem,
    int pageSize = maxPageSize,
    Map<String, String> query = const {},
    bool quiet = false,
  }) async {
    final items = <T>[];
    String? cursor;
    do {
      final page = await getPage(
        path,
        parseItem: parseItem,
        cursor: cursor,
        limit: pageSize,
        query: query,
        quiet: quiet,
      );
      items.addAll(page.items);
      cursor = page.nextCursor;
    } while (cursor != null);
    return items;
  }

  /// `POST` a JSON body. Returns the decoded body. See [getJson] for
  /// [quiet]. [receiveTimeout] replaces the usual timeout for an answer
  /// that takes longer.
  Future<Object?> postJson(
    String path,
    Object? body, {
    bool quiet = false,
    Duration? receiveTimeout,
  }) => _transport.send(
    'POST',
    path,
    body: body,
    quiet: quiet,
    receiveTimeout: receiveTimeout,
  );

  /// How long the Instance may stay silent while it answers a chat
  /// question. It sends no keep-alive, and a language model on a home
  /// server may think for minutes before its first word.
  static const chatIdleTimeout = Duration(minutes: 5);

  /// `POST` a JSON body and receive the streamed text of a chat answer; see
  /// [InstanceTransport.eventStream].
  ///
  /// `Accept` stays the JSON one of every request: the endpoint refuses
  /// `text/event-stream` (406), though that is what it answers with. Its
  /// own refusals are plain text rather than JSON: a [BadRequestError] with
  /// that text as its message.
  Stream<String> postForTextStream(String path, Object? body) =>
      _transport.eventStream(
        path,
        body,
        idleTimeout: chatIdleTimeout,
        errorOfText: (status, text) {
          final message = text.trim();
          return status == 400 &&
                  message.isNotEmpty &&
                  !message.startsWith(RegExp(r'[<{\[]'))
              ? BadRequestError(statusCode: status, message: message)
              : null;
        },
      );

  /// `PATCH` a JSON body. Returns the decoded body. See [getJson] for
  /// [quiet].
  Future<Object?> patchJson(String path, Object? body, {bool quiet = false}) =>
      _transport.send('PATCH', path, body: body, quiet: quiet);

  /// `DELETE` a resource. Accepts any 2xx answer, with or without a body.
  Future<void> delete(String path, {bool quiet = false}) =>
      _transport.delete(path, quiet: quiet);

  /// `DELETE` with [query], returning the decoded JSON answer, such as the
  /// remaining notes of `/api/documents/<id>/notes/?id=…`.
  Future<Object?> deleteJson(String path, {Map<String, String>? query}) =>
      _transport.send('DELETE', path, query: query);

  /// `GET` a binary resource such as `/api/documents/42/thumb/`. An HTML
  /// page instead of a file is [NotPaperlessAiError].
  Future<InstanceBinary> getBinary(String path, {Map<String, String>? query}) =>
      _transport.getBinary(path, query: query);

  /// `POST` a JSON [body] and stream the binary answer, such as the ZIP of
  /// `/api/documents/bulk_download/`, into [target] with [onProgress].
  /// [cancelToken] stops it and removes the partial file. An HTML page
  /// instead of a file is [NotPaperlessAiError].
  Future<InstanceDownloadedFile> postForDownload(
    String path,
    Object? body, {
    required File target,
    InstanceCancelToken? cancelToken,
    void Function(int received, int total)? onProgress,
    Duration receiveTimeout = const Duration(minutes: 5),
  }) => _transport.download(
    'POST',
    path,
    target: target,
    body: body,
    cancelToken: cancelToken,
    onProgress: onProgress,
    receiveTimeout: receiveTimeout,
  );

  /// `POST` a `multipart/form-data` body: [fields] (a field with several
  /// values is sent once per value) and each of [files] under its field
  /// name. Returns the decoded JSON answer.
  ///
  /// [onSendProgress] reports the bytes sent so far and the total.
  /// Cancelling [cancelToken] aborts the upload and throws
  /// [InstanceRequestCancelled].
  Future<Object?> postMultipart(
    String path, {
    Map<String, List<String>> fields = const {},
    required List<(String field, UploadFile file)> files,
    InstanceCancelToken? cancelToken,
    void Function(int sent, int total)? onSendProgress,
    Duration sendTimeout = const Duration(minutes: 5),
    Duration receiveTimeout = const Duration(minutes: 5),
  }) => _transport.postMultipart(
    path,
    fields: fields,
    files: files,
    cancelToken: cancelToken,
    onSendProgress: onSendProgress,
    sendTimeout: sendTimeout,
    receiveTimeout: receiveTimeout,
  );

  /// Releases the connection pool.
  void close() => _transport.close();

  /// [path] with the trailing slash Paperless-ngx needs.
  @visibleForTesting
  static String withTrailingSlash(String path) =>
      path.endsWith('/') ? path : '$path/';
}

/// The Paperless-ngx API on an [InstanceTransport]: the API Token in
/// `Authorization`, trailing slashes, the API version pinned in `Accept`
/// and learnt from the answers, and its error messages.
class _PaperlessNgxProtocol extends InstanceProtocol {
  _PaperlessNgxProtocol(this._token);

  final String? _token;

  int apiVersion = paperlessNgxApiVersion;
  String? instanceVersion;

  @override
  Map<String, Object?> get headers => {
    'authorization': ?_token == null ? null : 'Token $_token',
    // Django translates error messages; English ones stay comparable
    // across Instances.
    'accept-language': 'en',
  };

  @override
  String normalizePath(String path) =>
      PaperlessNgxClient.withTrailingSlash(path);

  /// Sends with the API version pinned now and, when the Instance answers
  /// 406 (the version is not or no longer offered), once more with the
  /// other one.
  @override
  Future<Response<T>> exchange<T>(InstanceSend<T> send) async {
    final sent = apiVersion;
    var response = await send({'accept': PaperlessNgxClient.jsonAccept(sent)});
    if (response.statusCode == 406) {
      final other = sent == paperlessNgxApiVersion
          ? paperlessNgxNewestApiVersion
          : paperlessNgxApiVersion;
      if (response.data case final ResponseBody stream) {
        await stream.stream.listen(null).cancel();
      }
      response = await send({'accept': PaperlessNgxClient.jsonAccept(other)});
      if (response.statusCode != 406) apiVersion = other;
    }
    _learnVersions(response);
    return response;
  }

  /// Takes the release from `X-Version` and, from `X-Api-Version` (the
  /// newest API version the Instance offers), the API version to speak.
  void _learnVersions(Response<Object?> response) {
    final version = response.headers.value('x-version')?.trim();
    if (version != null && version.isNotEmpty) instanceVersion = version;
    final offered = int.tryParse(
      response.headers.value('x-api-version')?.trim() ?? '',
    );
    if (offered != null && offered >= paperlessNgxApiVersion) {
      apiVersion = offered >= paperlessNgxNewestApiVersion
          ? paperlessNgxNewestApiVersion
          : paperlessNgxApiVersion;
    }
  }

  @override
  InstanceError mapError({
    required int status,
    required Object? json,
    required String? retryAfter,
    required DateTime Function() now,
  }) => mapPaperlessNgxHttpError(
    status: status,
    json: json,
    retryAfter: retryAfter,
    now: now,
  );

  @override
  bool isPermissionError(InstanceError error) => switch (error) {
    ForbiddenError() => true,
    BadRequestError(message: paperlessNgxAiDisabledMessage) => true,
    _ => false,
  };
}
