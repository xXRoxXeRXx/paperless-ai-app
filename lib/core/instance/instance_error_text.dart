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
      MissingScopeError(scope: ApiKeyScope.read) =>
        l10n.errorMissingReadPermission,
      MissingScopeError(:final scope?) => l10n.errorMissingScope(scope.name),
      MissingScopeError(scope: null) => l10n.errorMissingUnknownScope,
      ForbiddenError() => l10n.errorForbidden,
      RateLimitedError(:final retryAfter?) => l10n.errorRateLimited(
        retryAfter.inSeconds,
      ),
      RateLimitedError() => l10n.errorRateLimitedNoDelay,
      InternalError(:final statusCode) => l10n.errorInternal(statusCode),
      NotPaperlessAiError() => l10n.errorNotPaperlessAi,
      UnsupportedVersionError(:final found, :final minimum) =>
        l10n.errorUnsupportedVersion(found, minimum),
      InstanceNotSetUpError() => l10n.errorNotSetUp,
      NotFoundError() ||
      ConflictError() ||
      BadRequestError() => l10n.errorUnexpected,
    };
