import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'instance_error.dart';

/// Maximum bytes decoded from a non-2xx error body when reading raw binary
/// or streamed responses, so an oversized error payload cannot exhaust memory.
const maxInstanceErrorBodyBytes = 64 * 1024;

/// Whether [status] is a 2xx HTTP success code.
bool isSuccessStatus(int status) => status >= 200 && status < 300;

/// Decodes at most [maxInstanceErrorBodyBytes] of an error payload as UTF-8.
String decodeErrorBytes(List<int> data) {
  final slice = data.length <= maxInstanceErrorBodyBytes
      ? data
      : data is Uint8List
      ? Uint8List.sublistView(data, 0, maxInstanceErrorBodyBytes)
      : data.sublist(0, maxInstanceErrorBodyBytes);
  return utf8.decode(slice, allowMalformed: true);
}

/// Reads at most [maxInstanceErrorBodyBytes] from a streamed error [body]
/// and decodes them as UTF-8.
Future<String?> readErrorText(ResponseBody? body) async {
  if (body == null) return null;
  final buffer = BytesBuilder(copy: false);
  await for (final chunk in body.stream) {
    final remaining = maxInstanceErrorBodyBytes - buffer.length;
    if (chunk.length <= remaining) {
      buffer.add(chunk);
    } else {
      buffer.add(Uint8List.sublistView(chunk, 0, remaining));
      break;
    }
    if (buffer.length >= maxInstanceErrorBodyBytes) break;
  }
  return utf8.decode(buffer.takeBytes(), allowMalformed: true);
}

/// The decoded body when [contentType] indicates JSON and [data] is valid
/// JSON, otherwise null.
Object? parseJsonBody(String? contentType, String? data) {
  final isJson = contentType?.contains('json') ?? false;
  if (!isJson || data == null || data.isEmpty) return null;
  try {
    return jsonDecode(data);
  } on FormatException {
    return null;
  }
}

/// Extracts the filename from a `Content-Disposition` header, preferring
/// RFC 5987 `filename*=UTF-8''...` over quoted or bare `filename=`.
String? parseContentDispositionFileName(String? header) {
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

/// Parses a `Retry-After` header (delta seconds or HTTP-date), clamping any
/// non-positive wait to 1 second.
Duration? parseRetryAfter(String? header, {required DateTime Function() now}) {
  final seconds = int.tryParse(header?.trim() ?? '');
  if (seconds != null) return Duration(seconds: seconds < 1 ? 1 : seconds);
  if (header == null) return null;
  try {
    final at = HttpDate.parse(header);
    final wait = at.difference(now());
    return wait.isNegative ? const Duration(seconds: 1) : wait;
  } on FormatException {
    return null;
  } on HttpException {
    return null;
  }
}

/// Extracts the missing API Key scope from an error JSON body, where the
/// scope only appears in the message: `... the "read" scope`.
ApiKeyScope? parseMissingScope(Object? json) {
  final message = json is Map ? json['error'] : null;
  if (message is! String) return null;
  return ApiKeyScope.tryParse(
    RegExp(r'"([a-z]+)" scope').firstMatch(message)?.group(1),
  );
}

/// The type and text of what lies under [e] (a socket or TLS exception),
/// for the log. Carries no headers or bodies.
String describeDioCause(DioException e) {
  final cause = e.error ?? e.message;
  return '${e.type.name}: ${cause.runtimeType}: $cause';
}

/// TLS alerts a server sends when it wanted a client certificate and got
/// none, or did not accept the one it got. BoringSSL names a received
/// alert `…_ALERT_…`; a certificate the app itself refuses is
/// `CERTIFICATE_VERIFY_FAILED` instead. A TLS 1.3 server sends
/// `certificate_required` (116) for a missing certificate; a TLS 1.2
/// server, such as Go's (Caddy, Traefik) or OpenSSL's (HAProxy),
/// `handshake_failure` (40).
const _clientCertificateAlerts = [
  'ALERT_CERTIFICATE_REQUIRED',
  'ALERT_HANDSHAKE_FAILURE',
  'ALERT_BAD_CERTIFICATE',
  'ALERT_UNSUPPORTED_CERTIFICATE',
  'ALERT_CERTIFICATE_REVOKED',
  'ALERT_CERTIFICATE_EXPIRED',
  'ALERT_CERTIFICATE_UNKNOWN',
  'ALERT_UNKNOWN_CA',
  'ALERT_ACCESS_DENIED',
];

/// Whether [text], the text of a TLS or HTTP exception, names a TLS alert
/// in which the server asks for a client certificate or refuses one.
bool isClientCertificateAlert(String text) =>
    _clientCertificateAlerts.any(text.contains);

/// Whether an HTML answer with [status] and body [text] is nginx refusing
/// a request without a client certificate it accepts: with
/// `ssl_verify_client on` it completes the handshake and answers 400 "No
/// required SSL certificate was sent" or "The SSL certificate error".
bool isClientCertificateRefusal(int status, String? text) =>
    status == 400 &&
    text != null &&
    (text.contains('No required SSL certificate was sent') ||
        text.contains('The SSL certificate error'));

/// Maps a dio transport [DioException] to its [InstanceError].
InstanceError mapDioException(DioException e) {
  final cause = e.error;
  // Raised before connecting, such as by the local network check.
  if (cause is InstanceError) return cause;
  final description = describeDioCause(e);
  if (isClientCertificateAlert('$cause')) {
    return ClientCertificateRequiredError(cause: description);
  }
  if (cause is HandshakeException || cause is TlsException) {
    return CertificateError(cause: description);
  }
  return switch (e.type) {
    DioExceptionType.connectionTimeout => const TimeoutError(
      requestSent: false,
    ),
    DioExceptionType.sendTimeout ||
    DioExceptionType.receiveTimeout => const TimeoutError(),
    DioExceptionType.badCertificate => CertificateError(cause: description),
    // Dio's adapter gives a SocketException this type only while it
    // connects; a connection lost later has another type or cause.
    DioExceptionType.connectionError when cause is SocketException =>
      UnreachableError(cause: description, requestSent: false),
    _ => UnreachableError(cause: description),
  };
}

/// Maps a non-2xx HTTP status and parsed response details to its
/// [InstanceError].
InstanceError mapHttpError({
  required int status,
  required Object? json,
  required String? retryAfter,
  required DateTime Function() now,
}) {
  final code = json is Map ? json['code'] as String? : null;
  if (status >= 300 && status < 400) {
    return const NotPaperlessAiError(redirected: true);
  }
  if (status >= 500) return InternalError(statusCode: status);
  return switch (status) {
    401 => UnauthorizedError(code: code),
    403 when code == 'scope_missing' => MissingScopeError(
      scope: parseMissingScope(json),
    ),
    403 => ForbiddenError(code: code),
    404 => NotFoundError(code: code),
    409 => ConflictError(code: code),
    429 => RateLimitedError(retryAfter: parseRetryAfter(retryAfter, now: now)),
    _ => BadRequestError(
      statusCode: status,
      code: code,
      message: switch (json) {
        {'error': final String message} => message,
        _ => null,
      },
    ),
  };
}

/// Throws the matching [InstanceError] unless [response] has a 2xx status.
/// [text] is the body as text, read for the error details.
void expectSuccessResponse(
  Response<Object?> response,
  String? text, {
  required DateTime Function() now,
}) {
  final status = response.statusCode ?? 0;
  if (isSuccessStatus(status)) return;
  throw mapHttpError(
    status: status,
    json: parseJsonBody(
      response.headers.value(Headers.contentTypeHeader),
      text,
    ),
    retryAfter: response.headers.value('retry-after'),
    now: now,
  );
}
