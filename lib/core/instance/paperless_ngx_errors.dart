import 'instance_error.dart';
import 'instance_response_parser.dart' show parseRetryAfter;

/// The oldest Paperless-ngx release the app supports: the first that
/// accepts API version [paperlessNgxApiVersion].
const paperlessNgxMinimumVersion = '2.16.0';

/// The oldest Paperless-ngx API version the app speaks, and the one it
/// starts with: 2.16–2.20 and 3.x releases that still offer it accept it
/// (ADR 0003).
const paperlessNgxApiVersion = 9;

/// The newest Paperless-ngx API version the app speaks, used wherever the
/// Instance offers it (3.x).
const paperlessNgxNewestApiVersion = 10;

/// The plain text Paperless-ngx refuses an AI request with (400) while its AI
/// is switched off.
const paperlessNgxAiDisabledMessage = 'AI is required for this feature';

/// What a Paperless-ngx (Django REST framework) error body says, as one
/// line: `detail`, else `error`, else `non_field_errors`, else the field
/// errors as `field: message`. Null when it says nothing readable.
String? paperlessNgxErrorMessage(Object? json) {
  String? text(Object? value) => switch (value) {
    final String s when s.trim().isNotEmpty => s.trim(),
    final List<Object?> list => list.map(text).whereType<String>().firstOrNull,
    _ => null,
  };

  if (json is List) return text(json);
  if (json is! Map) return null;
  for (final key in const ['detail', 'error', 'non_field_errors']) {
    final message = text(json[key]);
    if (message != null) return message;
  }
  final fields = [
    for (final MapEntry(:key, :value) in json.entries)
      if (text(value) case final message?) '$key: $message',
  ];
  return fields.isEmpty ? null : fields.join('; ');
}

/// Maps a non-2xx HTTP status of a Paperless-ngx Instance, with its parsed
/// body [json], to its [InstanceError].
InstanceError mapPaperlessNgxHttpError({
  required int status,
  required Object? json,
  required String? retryAfter,
  required DateTime Function() now,
}) {
  // Django redirects to its login page or to add a missing trailing slash;
  // a proxy login redirects as well. None of them is an answer to use.
  if (status >= 300 && status < 400) {
    return const NotPaperlessAiError(redirected: true);
  }
  if (status >= 500) return InternalError(statusCode: status);
  final message = paperlessNgxErrorMessage(json);
  return switch (status) {
    401 => const UnauthorizedError(),
    403 => ForbiddenError(message: message),
    404 => const NotFoundError(),
    406 => const UnsupportedPaperlessNgxVersionError(
      minimum: paperlessNgxMinimumVersion,
    ),
    409 => const ConflictError(),
    429 => RateLimitedError(retryAfter: parseRetryAfter(retryAfter, now: now)),
    _ => BadRequestError(statusCode: status, message: message, body: json),
  };
}
