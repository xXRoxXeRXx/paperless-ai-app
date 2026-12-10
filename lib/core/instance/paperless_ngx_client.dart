import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../credentials/credentials.dart';
import '../upload/upload_file.dart';
import 'cursor_page.dart';
import 'instance_client.dart'
    show
        InstanceBinary,
        InstanceCancelToken,
        InstanceDownloadedFile,
        InstanceRequestCancelled;
import 'instance_download.dart';
import 'instance_error.dart';
import 'instance_response_parser.dart' as parser;
import 'instance_url.dart';
import 'paperless_ngx_errors.dart';

export 'paperless_ngx_errors.dart'
    show
        paperlessNgxApiVersion,
        paperlessNgxMinimumVersion,
        paperlessNgxNewestApiVersion;

/// The only code in the app that talks to a Paperless-ngx Instance over
/// the network; [InstanceClient] does the same for Paperless-AI.
///
/// It keeps the same rules (ADR 0003):
/// * HTTPS only, through an [InstanceUrl], and redirects are never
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
    HttpClientAdapter? httpAdapter,
    Duration timeout = const Duration(seconds: 15),
    this._onError,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now,
       _dio = Dio(
         BaseOptions(
           connectTimeout: timeout,
           receiveTimeout: timeout,
           sendTimeout: timeout,
           followRedirects: false,
           maxRedirects: 0,
           responseType: ResponseType.plain,
           validateStatus: (_) => true,
           headers: {
             'authorization': ?token == null ? null : 'Token $token',
             // Django translates error messages; English ones stay
             // comparable across Instances.
             'accept-language': 'en',
           },
         ),
       ) {
    if (httpAdapter != null) _dio.httpClientAdapter = httpAdapter;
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
         httpAdapter: httpAdapter,
         onError: onError,
         now: now,
       );

  /// The `Accept` header of JSON requests in API [version].
  static String jsonAccept([int version = paperlessNgxApiVersion]) =>
      'application/json; version=$version';

  int _apiVersion = paperlessNgxApiVersion;

  /// The API version JSON requests pin now: [paperlessNgxApiVersion] until
  /// the Instance tells it offers [paperlessNgxNewestApiVersion].
  int get apiVersion => _apiVersion;

  final InstanceUrl url;
  final Dio _dio;
  final DateTime Function() _now;
  final void Function(String method, String path, InstanceError error)?
  _onError;
  final _permissionErrors = StreamController<InstanceError>.broadcast();

  String? _instanceVersion;

  /// The Paperless-ngx release the Instance last sent in its `X-Version`
  /// header, such as `2.20.0`; null before any answer carried it.
  String? get instanceVersion => _instanceVersion;

  /// Every [ForbiddenError] a request ran into, except those of quiet
  /// requests. The Capabilities listen here to re-check what the user may
  /// do.
  Stream<InstanceError> get permissionErrors => _permissionErrors.stream;

  /// `GET` a JSON resource. Returns the decoded body.
  ///
  /// A [quiet] request does not announce permission errors on
  /// [permissionErrors].
  Future<Object?> getJson(
    String path, {
    Map<String, String>? query,
    bool quiet = false,
  }) => _send('GET', path, query: query, quiet: quiet);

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
  Future<List<T>> getAllPages<T>(
    String path, {
    required T? Function(Object? json) parseItem,
    int pageSize = 500,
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
  /// [quiet].
  Future<Object?> postJson(String path, Object? body, {bool quiet = false}) =>
      _send('POST', path, body: body, quiet: quiet);

  /// `PATCH` a JSON body. Returns the decoded body. See [getJson] for
  /// [quiet].
  Future<Object?> patchJson(String path, Object? body, {bool quiet = false}) =>
      _send('PATCH', path, body: body, quiet: quiet);

  /// `DELETE` a resource. Accepts any 2xx answer, with or without a body.
  Future<void> delete(String path, {bool quiet = false}) => _guard(
    () async {
      final response = await _call<String>('DELETE', path);
      _expectSuccess(response, response.data);
    },
    method: 'DELETE',
    path: path,
    quiet: quiet,
  );

  /// `DELETE` with [query], returning the decoded JSON answer, such as the
  /// remaining notes of `/api/documents/<id>/notes/?id=…`.
  Future<Object?> deleteJson(String path, {Map<String, String>? query}) =>
      _send('DELETE', path, query: query);

  /// `GET` a binary resource such as `/api/documents/42/thumb/`. An HTML
  /// page instead of a file is [NotPaperlessAiError].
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
          if (!parser.isSuccessStatus(response.statusCode ?? 0)) {
            _expectSuccess(response, parser.decodeErrorBytes(data));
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
  }) async {
    if (cancelToken?.isCancelled ?? false) {
      throw const InstanceRequestCancelled();
    }
    final response = await _guard(
      () async {
        final response = await _call<ResponseBody>(
          'POST',
          path,
          body: body,
          responseType: ResponseType.stream,
          headers: {'accept': '*/*'},
          receiveTimeout: receiveTimeout,
          cancelToken: cancelToken?.dioToken,
        );
        if (!parser.isSuccessStatus(response.statusCode ?? 0)) {
          _expectSuccess(response, await parser.readErrorText(response.data));
        }
        final contentType = response.headers.value(Headers.contentTypeHeader);
        if (contentType?.contains('text/html') ?? false) {
          await response.data?.stream.listen(null).cancel();
          throw const NotPaperlessAiError();
        }
        return response;
      },
      method: 'POST',
      path: path,
    );
    return streamResponseToFile(
      response: response,
      target: target,
      path: path,
      method: 'POST',
      cancelToken: cancelToken?.dioToken,
      onProgress: onProgress,
      onError: _onError,
    );
  }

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
        sendTimeout: sendTimeout,
        receiveTimeout: receiveTimeout,
        cancelToken: cancelToken?.dioToken,
        onSendProgress: onSendProgress,
      );
      return _checkedJson(response);
    },
    method: 'POST',
    path: path,
  );

  /// Releases the connection pool.
  void close() {
    _dio.close(force: true);
    _permissionErrors.close();
  }

  /// [path] with the trailing slash Paperless-ngx needs.
  @visibleForTesting
  static String withTrailingSlash(String path) =>
      path.endsWith('/') ? path : '$path/';

  Future<Object?> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    bool quiet = false,
  }) => _guard(
    () async => _checkedJson(
      await _call<String>(method, path, query: query, body: body),
    ),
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
      if (!quiet) _onError?.call(method, path, e);
      if (e is ForbiddenError && !quiet && !_permissionErrors.isClosed) {
        _permissionErrors.add(e);
      }
      rethrow;
    }
  }

  /// The decoded JSON of a 2xx [response]; throws the matching
  /// [InstanceError] otherwise, or [NotPaperlessAiError] for non-JSON.
  Object? _checkedJson(Response<String> response) {
    _expectSuccess(response, response.data);
    final contentType = response.headers.value(Headers.contentTypeHeader);
    if (!(contentType?.contains('json') ?? false)) {
      throw const NotPaperlessAiError();
    }
    return parser.parseJsonBody(contentType, response.data);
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
    Future<Response<T>> send(int version, Object? data) => _dio.requestUri<T>(
      url.resolve(withTrailingSlash(path), query),
      data: data,
      cancelToken: cancelToken,
      onSendProgress: onSendProgress,
      options: Options(
        method: method,
        // Dio sets the multipart boundary itself.
        contentType: body == null || body is FormData
            ? null
            : Headers.jsonContentType,
        responseType: responseType,
        headers: {'accept': jsonAccept(version), ...?headers},
        sendTimeout: sendTimeout,
        receiveTimeout: receiveTimeout,
      ),
    );

    try {
      final sent = _apiVersion;
      var response = await send(sent, body);
      // The version sent is not (or no longer) offered: ask once more with
      // the other one. A multipart body is sent again as a fresh copy, its
      // files read again from the start.
      if (response.statusCode == 406) {
        final other = sent == paperlessNgxApiVersion
            ? paperlessNgxNewestApiVersion
            : paperlessNgxApiVersion;
        if (response.data case final ResponseBody stream) {
          await stream.stream.listen(null).cancel();
        }
        response = await send(other, body is FormData ? body.clone() : body);
        if (response.statusCode != 406) _apiVersion = other;
      }
      _learnVersions(response);
      return response;
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) {
        throw const InstanceRequestCancelled();
      }
      throw parser.mapDioException(e);
    }
  }

  /// Takes the release from `X-Version` and, from `X-Api-Version` (the
  /// newest API version the Instance offers), the API version to speak.
  void _learnVersions(Response<Object?> response) {
    final version = response.headers.value('x-version')?.trim();
    if (version != null && version.isNotEmpty) _instanceVersion = version;
    final offered = int.tryParse(
      response.headers.value('x-api-version')?.trim() ?? '',
    );
    if (offered != null && offered >= paperlessNgxApiVersion) {
      _apiVersion = offered >= paperlessNgxNewestApiVersion
          ? paperlessNgxNewestApiVersion
          : paperlessNgxApiVersion;
    }
  }

  void _expectSuccess(Response<Object?> response, String? text) {
    final status = response.statusCode ?? 0;
    if (parser.isSuccessStatus(status)) return;
    throw mapPaperlessNgxHttpError(
      status: status,
      json: parser.parseJsonBody(
        response.headers.value(Headers.contentTypeHeader),
        text,
      ),
      retryAfter: response.headers.value('retry-after'),
      now: _now,
    );
  }
}
