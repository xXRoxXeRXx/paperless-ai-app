import '../../l10n/generated/app_localizations.dart';
import 'instance_error.dart';
import 'paperless_ngx_sso.dart' show ssoRedirectUri;

/// The translated, user-facing message for an [InstanceError].
String instanceErrorText(
  AppLocalizations l10n,
  InstanceError error,
) => switch (error) {
  InvalidUrlError() => l10n.errorInvalidUrl,
  InsecureUrlError() => l10n.errorInsecureUrl,
  LocalHttpNotAllowedError() => l10n.errorLocalHttpNotAllowed,
  InvalidProxyHeaderError(:final problem, :final name) => switch (problem) {
    ProxyHeaderProblem.incomplete => l10n.errorProxyHeaderIncomplete,
    ProxyHeaderProblem.invalidName => l10n.errorProxyHeaderInvalidName(name),
    ProxyHeaderProblem.reservedName => l10n.errorProxyHeaderReserved(name),
    ProxyHeaderProblem.duplicateName => l10n.errorProxyHeaderDuplicate(name),
    ProxyHeaderProblem.invalidValue => l10n.errorProxyHeaderInvalidValue(name),
  },
  InvalidClientCertificateError(:final problem) => switch (problem) {
    ClientCertificateProblem.unreadable =>
      l10n.errorClientCertificateUnreadable,
    ClientCertificateProblem.wrongPassword =>
      l10n.errorClientCertificateWrongPassword,
    ClientCertificateProblem.noPrivateKey =>
      l10n.errorClientCertificateNoPrivateKey,
  },
  ClientCertificateRequiredError() => l10n.errorClientCertificateRequired,
  UnreachableError() => l10n.errorUnreachable,
  CertificateError() => l10n.errorCertificate,
  TimeoutError() => l10n.errorTimeout,
  UnauthorizedError() => l10n.errorUnauthorized,
  InvalidCredentialsError() => l10n.errorInvalidCredentials,
  InvalidApiTokenError() => l10n.errorInvalidApiToken,
  InvalidApiKeyError() => l10n.errorInvalidApiKey,
  SsoCancelledError() => l10n.errorSsoCancelled,
  SsoNeedsHttpsError() => l10n.errorSsoNeedsHttps,
  SsoProviderError(code: 'invalid_code') => l10n.errorSsoExpired,
  SsoProviderError(code: 'access_denied', :final description?) =>
    l10n.errorSsoRefused(description),
  SsoProviderError(:final code) when _isSetupProblem(code) =>
    l10n.errorSsoSetup(ssoRedirectUri),
  SsoProviderError(:final code) => l10n.errorSsoProvider(code ?? '?'),
  SsoNotAcceptedError() => l10n.errorSsoNotAccepted(ssoRedirectUri),
  PasswordSignInDisabledError() => l10n.errorPasswordSignInDisabled,
  InvalidTwoFactorCodeError() => l10n.errorInvalidTwoFactorCode,
  TwoFactorTicketExpiredError() => l10n.errorTwoFactorTicketExpired,
  TwoFactorLockedError() => l10n.errorTwoFactorLocked,
  MissingScopeError(scope: ApiKeyScope.read) => l10n.errorMissingReadPermission,
  MissingScopeError(:final scope?) => l10n.errorMissingScope(scope.name),
  MissingScopeError(scope: null) => l10n.errorMissingUnknownScope,
  ForbiddenError() || DocumentOwnerOnlyError() => l10n.errorForbidden,
  NoDocumentPermissionError() => l10n.errorNoDocumentPermission,
  NoSelectedDocumentPermissionError() => l10n.errorNoSelectedDocumentPermission,
  CustomFieldRejectedError() => l10n.errorCustomFieldRejected,
  NameAlreadyExistsError() => l10n.errorNameAlreadyExists,
  RateLimitedError(:final retryAfter?) => l10n.errorRateLimited(
    retryAfter.inSeconds,
  ),
  RateLimitedError() => l10n.errorRateLimitedNoDelay,
  InternalError(:final statusCode)
      when statusCode == 502 || statusCode == 503 || statusCode == 504 =>
    l10n.errorServiceUnavailable(statusCode),
  InternalError(:final statusCode) => l10n.errorInternal(statusCode),
  NotPaperlessAiError(redirected: true) => l10n.errorRedirected,
  NotPaperlessAiError() => l10n.errorNotPaperlessAi,
  UnsupportedVersionError(:final found, :final minimum) =>
    l10n.errorUnsupportedVersion(found, minimum),
  UnsupportedPaperlessNgxVersionError(:final minimum) =>
    l10n.errorUnsupportedPaperlessNgxVersion(minimum),
  InstanceNotSetUpError() => l10n.errorNotSetUp,
  NotFoundError() ||
  ConflictError() ||
  BadRequestError() => l10n.errorUnexpected,
};

/// The translated message for any failure: [instanceErrorText] for an
/// [InstanceError], a generic one for anything else.
String errorText(AppLocalizations l10n, Object? error) => error is InstanceError
    ? instanceErrorText(l10n, error)
    : l10n.errorUnexpected;

/// OAuth errors that mean the provider's client is not set up for the
/// app (no public client, PKCE or redirect URI), not a passing failure.
bool _isSetupProblem(String? code) => switch (code) {
  'invalid_client' ||
  'unauthorized_client' ||
  'invalid_request' ||
  'invalid_grant' ||
  'unsupported_response_type' => true,
  _ => code != null && code.startsWith('http_4'),
};
