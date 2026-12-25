/// Everything that can go wrong when talking to an Instance.
///
/// The Instance client turns every failure into one of these types, so the
/// rest of the app never sees dio or socket exceptions. None of them carries
/// the API Key, so they are safe to log or show.
sealed class InstanceError implements Exception {
  const InstanceError();

  /// Whether the request may have reached the Instance without its answer
  /// coming back (a timeout, a lost connection or a gateway that gave up
  /// waiting): what it asked for may have happened, or still happen.
  bool get answerLost => switch (this) {
    TimeoutError(:final requestSent) ||
    UnreachableError(:final requestSent) => requestSent,
    // A reverse proxy lost the Instance or gave up waiting for it.
    // Cloudflare's: 520 (the Instance's answer broke off), 522 (it
    // stopped responding) and 524 (no answer in time). Its 521, 523, 525
    // and 526 mean that it never reached the Instance.
    InternalError(statusCode: 502 || 504 || 520 || 522 || 524) => true,
    _ => false,
  };

  @override
  String toString() => runtimeType.toString();
}

/// The text the user entered is not a usable URL.
final class InvalidUrlError extends InstanceError {
  const InvalidUrlError();
}

/// Plain `http://` to a host that is not in the home network or a VPN:
/// it resolves to no such address (ADR 0009), or the URL must be HTTPS,
/// as an identity provider's must. Nothing was sent.
final class InsecureUrlError extends InstanceError {
  const InsecureUrlError();
}

/// The URL uses plain `http://`, but the user has not allowed local HTTP
/// in the advanced sign-in options.
final class LocalHttpNotAllowedError extends InstanceError {
  const LocalHttpNotAllowedError();
}

/// What is wrong with a Proxy Header the user entered.
enum ProxyHeaderProblem {
  /// A name without a value, or a value without a name.
  incomplete,

  /// The name is no valid HTTP header name.
  invalidName,

  /// The name is one the app sets itself, such as `Authorization`.
  reservedName,

  /// The name was entered twice.
  duplicateName,

  /// The value is not one line of visible text.
  invalidValue,
}

/// A Proxy Header the user entered cannot be sent. Carries the header's
/// [name], never its value.
final class InvalidProxyHeaderError extends InstanceError {
  const InvalidProxyHeaderError(this.problem, this.name);

  final ProxyHeaderProblem problem;

  /// The header's name as typed; empty when only a value was typed.
  final String name;

  @override
  String toString() => 'InvalidProxyHeaderError(${problem.name})';
}

/// What is wrong with a Client Certificate file the user picked.
enum ClientCertificateProblem {
  /// The file is no PKCS#12 file the app can read, or its certificate and
  /// key do not fit together.
  unreadable,

  /// The password does not open the file.
  wrongPassword,

  /// The file holds a certificate but no private key.
  noPrivateKey,
}

/// A Client Certificate file cannot be used. Carries neither the file nor
/// its password.
final class InvalidClientCertificateError extends InstanceError {
  const InvalidClientCertificateError(this.problem);

  final ClientCertificateProblem problem;

  @override
  String toString() => 'InvalidClientCertificateError(${problem.name})';
}

/// The server in front of the Instance asked for a client certificate
/// during the TLS handshake and got none, or refused the one the app
/// presented (mutual TLS).
final class ClientCertificateRequiredError extends InstanceError {
  const ClientCertificateRequiredError({this.cause});

  /// What went wrong underneath (exception type and text), for the log only.
  final String? cause;
}

/// DNS lookup or TCP connection failed, or the connection was lost.
final class UnreachableError extends InstanceError {
  const UnreachableError({this.cause, this.requestSent = true});

  /// False when no connection was made, so the Instance got nothing;
  /// otherwise it may have received the request and acted on it.
  final bool requestSent;

  /// What went wrong underneath (exception type and text), for the log only.
  final String? cause;
}

/// The TLS handshake failed (untrusted, expired or mismatched certificate).
final class CertificateError extends InstanceError {
  const CertificateError({this.cause});

  /// What went wrong underneath (exception type and text), for the log only.
  final String? cause;
}

/// The Instance did not answer in time.
final class TimeoutError extends InstanceError {
  const TimeoutError({this.requestSent = true});

  /// See [UnreachableError.requestSent].
  final bool requestSent;
}

/// HTTP 401: the API Key is invalid, expired or revoked. The Instance does
/// not tell these apart.
final class UnauthorizedError extends InstanceError {
  const UnauthorizedError({this.code});

  final String? code;
}

/// HTTP 401 on `POST /api/auth/token`: the username or password is wrong.
final class InvalidCredentialsError extends InstanceError {
  const InvalidCredentialsError();
}

/// HTTP 401 for a pasted Paperless-ngx API Token: the Instance does not
/// accept it.
final class InvalidApiTokenError extends InstanceError {
  const InvalidApiTokenError();
}

/// A pasted Paperless-AI API Key is not accepted by the Instance.
final class InvalidApiKeyError extends InstanceError {
  const InvalidApiKeyError();
}

/// The user closed the browser before signing in with single sign-on.
final class SsoCancelledError extends InstanceError {
  const SsoCancelledError();
}

/// Single sign-on in the system browser is refused for a plain HTTP
/// Instance reached by a name: the browser resolves the name on its own,
/// perhaps through public DNS, so the app's local network check cannot
/// cover it (ADR 0009). An IP address or HTTPS works.
final class SsoNeedsHttpsError extends InstanceError {
  const SsoNeedsHttpsError();
}

/// The identity provider refused the single sign-on, or answered in a way
/// that does not fit it (such as a callback for another sign-in). [code]
/// is the OAuth `error`, for example `access_denied` or `invalid_client`;
/// [description] its `error_description`. Neither carries a secret.
final class SsoProviderError extends InstanceError {
  const SsoProviderError({this.code, this.description});

  final String? code;
  final String? description;

  @override
  String toString() => 'SsoProviderError($code)';
}

/// The Instance did not accept the sign-in at its identity provider: the
/// provider's client is not set up for the app, no user there belongs to
/// this account, or new users may not sign up.
final class SsoNotAcceptedError extends InstanceError {
  const SsoNotAcceptedError();
}

/// HTTP 403 on `POST /api/auth/token`: password sign-in is disabled on this
/// Instance (for example SSO/OIDC-only setups).
final class PasswordSignInDisabledError extends InstanceError {
  const PasswordSignInDisabledError();
}

/// `POST /api/auth/token` 2FA verification: the verification code was wrong.
final class InvalidTwoFactorCodeError extends InstanceError {
  const InvalidTwoFactorCodeError();
}

/// `POST /api/auth/token` 2FA verification: the 2FA ticket expired or is no
/// longer valid; the user must sign in again.
final class TwoFactorTicketExpiredError extends InstanceError {
  const TwoFactorTicketExpiredError();
}

/// `POST /api/auth/token` 2FA verification: too many failed 2FA attempts
/// locked verification.
final class TwoFactorLockedError extends InstanceError {
  const TwoFactorLockedError();
}

/// A permission an API Key can be given on the Instance.
enum ApiKeyScope {
  read,
  write,
  delete,
  metadata,
  upload,
  chat,
  mcp,
  webhook,
  admin;

  /// The scope named [value], or null for a name the app does not know.
  static ApiKeyScope? tryParse(String? value) {
    for (final scope in values) {
      if (scope.name == value) return scope;
    }
    return null;
  }
}

/// HTTP 403 `scope_missing`: the API Key lacks a scope (permission).
final class MissingScopeError extends InstanceError {
  const MissingScopeError({this.scope});

  /// The missing scope, or null when the Instance did not name one the app
  /// knows.
  final ApiKeyScope? scope;

  @override
  String toString() => 'MissingScopeError(${scope?.name ?? 'unknown'})';
}

/// Any other HTTP 403 (for example `admin_required`).
final class ForbiddenError extends InstanceError {
  const ForbiddenError({this.code, this.message});

  final String? code;

  /// What the Instance said, when it said something (Paperless-ngx: the
  /// DRF `detail`). For logs and matching only; never shown as is.
  final String? message;

  @override
  String toString() => 'ForbiddenError(${code ?? '-'})';
}

/// Paperless-ngx refused to change or delete one Document (403): the
/// user lacks the permission for that Document, whatever they may do with
/// others.
final class NoDocumentPermissionError extends InstanceError {
  const NoDocumentPermissionError();

  @override
  String toString() => 'NoDocumentPermissionError';
}

/// Paperless-ngx refused a bulk edit (403): the user lacks the permission
/// for at least one of the selected Documents, so none was changed.
final class NoSelectedDocumentPermissionError extends InstanceError {
  const NoSelectedDocumentPermissionError();

  @override
  String toString() => 'NoSelectedDocumentPermissionError';
}

/// Paperless-ngx refused to edit or split the pages of a Document (403):
/// only its owner may.
final class DocumentOwnerOnlyError extends InstanceError {
  const DocumentOwnerOnlyError();

  @override
  String toString() => 'DocumentOwnerOnlyError';
}

/// Paperless-ngx refused the value of Custom Field [fieldId] (400), and
/// with it the whole change: nothing was saved.
final class CustomFieldRejectedError extends InstanceError {
  const CustomFieldRejectedError(this.fieldId);

  final int fieldId;

  @override
  String toString() => 'CustomFieldRejectedError($fieldId)';
}

/// A tag, correspondent or document type with this name exists already
/// (Paperless-ngx's unique constraint on owner and name).
final class NameAlreadyExistsError extends InstanceError {
  const NameAlreadyExistsError();

  @override
  String toString() => 'NameAlreadyExistsError';
}

/// HTTP 429: the API Key used up its rate limit.
final class RateLimitedError extends InstanceError {
  const RateLimitedError({this.retryAfter});

  /// How long to wait before trying again, from `Retry-After`.
  final Duration? retryAfter;

  @override
  String toString() => 'RateLimitedError(${retryAfter?.inSeconds}s)';
}

/// HTTP 404.
final class NotFoundError extends InstanceError {
  const NotFoundError({this.code});

  final String? code;
}

/// HTTP 409 (feature disabled, not supported in this archive mode, ...).
final class ConflictError extends InstanceError {
  const ConflictError({this.code});

  final String? code;

  @override
  String toString() => 'ConflictError(${code ?? '-'})';
}

/// Any other HTTP 4xx, usually 400 because the request body was rejected.
final class BadRequestError extends InstanceError {
  const BadRequestError({
    required this.statusCode,
    this.code,
    this.message,
    this.body,
  });

  final int statusCode;
  final String? code;

  /// What the Instance said, when it said something (Paperless-AI: its
  /// `error`; Paperless-ngx: the DRF `detail`, `non_field_errors` or field
  /// errors). For logs and matching
  /// only; never shown as is.
  final String? message;

  /// The decoded error body of a Paperless-ngx answer, such as DRF's field
  /// errors, for telling which submitted value was refused. Never shown
  /// as is.
  final Object? body;

  @override
  String toString() => 'BadRequestError($statusCode)';
}

/// HTTP 5xx: the Instance (or the reverse proxy in front of it) failed.
final class InternalError extends InstanceError {
  const InternalError({required this.statusCode});

  final int statusCode;

  @override
  String toString() => 'InternalError($statusCode)';
}

/// Something answered, but not like a supported Instance, Paperless-AI 4.8+
/// or Paperless-ngx (HTML, a redirect to a login page, missing version,
/// ...).
final class NotPaperlessAiError extends InstanceError {
  const NotPaperlessAiError({this.redirected = false});

  /// The answer was a redirect, most often a reverse proxy sending the app
  /// to its sign-in page: Proxy Headers may be missing or wrong.
  final bool redirected;

  @override
  String toString() =>
      redirected ? 'NotPaperlessAiError(redirected)' : 'NotPaperlessAiError';
}

/// The Instance runs a Paperless-AI version older than [minimum].
final class UnsupportedVersionError extends InstanceError {
  const UnsupportedVersionError({required this.found, required this.minimum});

  final String found;
  final String minimum;

  @override
  String toString() => 'UnsupportedVersionError($found < $minimum)';
}

/// The Paperless-ngx Instance does not accept the API version the app
/// speaks (HTTP 406): it is older than [minimum], or no longer offers that
/// version.
final class UnsupportedPaperlessNgxVersionError extends InstanceError {
  const UnsupportedPaperlessNgxVersionError({required this.minimum});

  final String minimum;

  @override
  String toString() => 'UnsupportedPaperlessNgxVersionError(< $minimum)';
}

/// The Instance has not finished its first-time setup.
final class InstanceNotSetUpError extends InstanceError {
  const InstanceNotSetUpError();
}
