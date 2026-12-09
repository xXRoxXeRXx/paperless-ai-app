import '../../l10n/generated/app_localizations.dart';
import 'instance_error.dart';

/// The translated, user-facing message for an [InstanceError].
String instanceErrorText(AppLocalizations l10n, InstanceError error) =>
    switch (error) {
      InvalidUrlError() => l10n.errorInvalidUrl,
      InsecureUrlError() => l10n.errorInsecureUrl,
      UnreachableError() => l10n.errorUnreachable,
      CertificateError() => l10n.errorCertificate,
      TimeoutError() => l10n.errorTimeout,
      UnauthorizedError() => l10n.errorUnauthorized,
      InvalidCredentialsError() => l10n.errorInvalidCredentials,
      InvalidApiTokenError() => l10n.errorInvalidApiToken,
      PasswordSignInDisabledError() => l10n.errorPasswordSignInDisabled,
      InvalidTwoFactorCodeError() => l10n.errorInvalidTwoFactorCode,
      TwoFactorTicketExpiredError() => l10n.errorTwoFactorTicketExpired,
      TwoFactorLockedError() => l10n.errorTwoFactorLocked,
      MissingScopeError(scope: ApiKeyScope.read) =>
        l10n.errorMissingReadPermission,
      MissingScopeError(:final scope?) => l10n.errorMissingScope(scope.name),
      MissingScopeError(scope: null) => l10n.errorMissingUnknownScope,
      ForbiddenError() => l10n.errorForbidden,
      NoDocumentPermissionError() => l10n.errorNoDocumentPermission,
      NameAlreadyExistsError() => l10n.errorNameAlreadyExists,
      RateLimitedError(:final retryAfter?) => l10n.errorRateLimited(
        retryAfter.inSeconds,
      ),
      RateLimitedError() => l10n.errorRateLimitedNoDelay,
      InternalError(:final statusCode)
          when statusCode == 502 || statusCode == 503 || statusCode == 504 =>
        l10n.errorServiceUnavailable(statusCode),
      InternalError(:final statusCode) => l10n.errorInternal(statusCode),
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
