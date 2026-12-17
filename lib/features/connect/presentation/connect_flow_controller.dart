import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/connection_controller.dart';
import '../../../core/credentials/credentials.dart';
import '../../../core/instance/client_certificate.dart';
import '../../../core/instance/instance_auth.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_url.dart';
import '../../../core/instance/paperless_ngx_sso.dart';
import '../../../core/logging/app_log.dart';

/// The two stages the connect flow shows the user. The 2FA prompt is part
/// of [signIn].
enum ConnectStage { instanceUrl, signIn }

/// How the user signs in on the [SignInStep]: with username and
/// [password], or with a pasted [apiToken] (an API Key on Paperless-AI, an
/// API Token on Paperless-ngx) for users on single sign-on without a
/// password.
enum SignInMethod { password, apiToken }

/// Where the connect flow stands. Each step carries only what it needs, so
/// a sign-in without a checked Instance URL, or a 2FA prompt without its
/// challenge, cannot be represented.
sealed class ConnectFlowState {
  const ConnectFlowState({this.busy = false, this.requestError});

  /// A request to the Instance is running; inputs are locked.
  final bool busy;

  /// Why the last request failed, if it did: an [InstanceError], or
  /// anything else that went wrong, such as the device's secure storage.
  final Object? requestError;

  ConnectStage get stage;
}

/// Step 1: the user types the Instance URL and, under the advanced
/// sign-in options, any Proxy Headers and a Client Certificate.
final class UrlStep extends ConnectFlowState {
  const UrlStep({
    super.busy,
    super.requestError,
    this.urlError,
    this.proxyHeadersError,
    this.clientCertificateError,
  });

  /// Why the typed URL was refused before anything was sent.
  final InstanceError? urlError;

  /// Why the typed Proxy Headers were refused before anything was sent.
  final InvalidProxyHeaderError? proxyHeadersError;

  /// Why the picked Client Certificate file cannot be used.
  final InvalidClientCertificateError? clientCertificateError;

  /// Whether an error names something under the advanced sign-in options,
  /// so they should open: the Allow local HTTP switch, a Proxy Header, the
  /// Client Certificate, a redirect that a reverse proxy's missing Proxy
  /// Headers may cause, or a server asking for a client certificate.
  bool get pointsToAdvancedOptions =>
      urlError is LocalHttpNotAllowedError ||
      proxyHeadersError != null ||
      clientCertificateError != null ||
      switch (requestError) {
        NotPaperlessAiError(redirected: true) => true,
        ClientCertificateRequiredError() => true,
        _ => false,
      };

  @override
  ConnectStage get stage => ConnectStage.instanceUrl;
}

/// A Paperless-AI Instance lets apps sign in with single sign-on.
class AppSsoOffer {
  const AppSsoOffer({this.label});

  /// The button label the admin chose; null for the app's own.
  final String? label;

  @override
  bool operator ==(Object other) =>
      other is AppSsoOffer && other.label == label;

  @override
  int get hashCode => label.hashCode;
}

/// A step after the Instance at [url] passed the check.
sealed class InstanceCheckedStep extends ConnectFlowState {
  const InstanceCheckedStep({
    required this.url,
    required this.instanceType,
    this.proxyHeaders = ProxyHeaders.none,
    this.clientCertificate,
    this.ssoProviders = const [],
    this.appSso,
    super.busy,
    super.requestError,
  });

  final InstanceUrl url;

  /// The single sign-on providers the Instance offers apps; each gets a
  /// button on the sign-in step. Only a Paperless-ngx Instance (3.0 and
  /// newer) names any.
  final List<NgxSsoProvider> ssoProviders;

  /// Whether a Paperless-AI Instance (4.10+) lets the app sign in with
  /// single sign-on; null when it does not.
  final AppSsoOffer? appSso;

  /// The Proxy Headers [url] was checked with; every later request and the
  /// Account carry them. Secret values.
  final ProxyHeaders proxyHeaders;

  /// The Client Certificate [url] was checked with; every later request
  /// presents it and the Account carries it. Secret.
  final ClientCertificate? clientCertificate;

  /// What the check found at [url]; shown so the user can confirm it.
  final InstanceType instanceType;

  @override
  ConnectStage get stage => ConnectStage.signIn;
}

/// Step 2: the user signs in to the checked Instance at [url].
final class SignInStep extends InstanceCheckedStep {
  const SignInStep({
    required super.url,
    required super.instanceType,
    super.proxyHeaders,
    super.clientCertificate,
    super.ssoProviders,
    super.appSso,
    super.busy,
    super.requestError,
    this.method = SignInMethod.password,
    this.usernameMissing = false,
    this.passwordMissing = false,
    this.tokenMissing = false,
    this.passwordSignInDisabled = false,
    this.appSsoHint = false,
  });

  final SignInMethod method;

  /// The Instance refused password sign-in for everyone: only a pasted API
  /// Key gets in, so the step offers nothing else.
  final bool passwordSignInDisabled;

  /// The browser of a single sign-on at Paperless-AI was closed without an
  /// answer. Paperless-AI shows a refusal for an app it does not allow in
  /// the browser, never to the app, so the step says how an admin allows
  /// it.
  final bool appSsoHint;

  /// The username was left empty.
  final bool usernameMissing;

  /// The password was left empty.
  final bool passwordMissing;

  /// The API Token was left empty.
  final bool tokenMissing;

  /// This step at the same Instance with a fresh status: anything not given
  /// is cleared, except the sign-in [method] and [passwordSignInDisabled]
  /// unless given.
  SignInStep withStatus({
    bool busy = false,
    Object? requestError,
    SignInMethod? method,
    bool usernameMissing = false,
    bool passwordMissing = false,
    bool tokenMissing = false,
    bool? passwordSignInDisabled,
    bool appSsoHint = false,
  }) => SignInStep(
    url: url,
    instanceType: instanceType,
    proxyHeaders: proxyHeaders,
    clientCertificate: clientCertificate,
    ssoProviders: ssoProviders,
    appSso: appSso,
    busy: busy,
    requestError: requestError,
    method: method ?? this.method,
    usernameMissing: usernameMissing,
    passwordMissing: passwordMissing,
    tokenMissing: tokenMissing,
    passwordSignInDisabled:
        passwordSignInDisabled ?? this.passwordSignInDisabled,
    appSsoHint: appSsoHint,
  );
}

/// What a [TwoFactorStep] needs to finish signing in once the code is
/// entered. Transient: it lives only in the step, is never persisted, and
/// is dropped on every way out.
sealed class TwoFactorChallenge {
  const TwoFactorChallenge();
}

/// Paperless-AI hands out a ticket that stands for the checked password.
final class TicketChallenge extends TwoFactorChallenge {
  const TicketChallenge(this.ticket);

  final String ticket;

  @override
  String toString() => 'TicketChallenge(<redacted>)';
}

/// Paperless-ngx hands out nothing: username and password go again with
/// the code, so they are held here until then.
final class CredentialsChallenge extends TwoFactorChallenge {
  const CredentialsChallenge({required this.username, required this.password});

  final String username;
  final String password;

  @override
  String toString() => 'CredentialsChallenge(<redacted>)';
}

/// Paperless-ngx signed the user in with single sign-on and waits for the
/// code under this session of its headless API.
final class SsoSessionChallenge extends TwoFactorChallenge {
  const SsoSessionChallenge(this.sessionToken);

  final String sessionToken;

  @override
  String toString() => 'SsoSessionChallenge(<redacted>)';
}

/// Step 2, inline: the Instance at [url] asked for a two-factor code.
///
/// [challenge] is transient: it lives only in this state while the prompt
/// is open, is never persisted, and is dropped on every way out.
final class TwoFactorStep extends InstanceCheckedStep {
  const TwoFactorStep({
    required super.url,
    required super.instanceType,
    super.proxyHeaders,
    super.clientCertificate,
    super.ssoProviders,
    super.appSso,
    required this.challenge,
    super.busy,
    super.requestError,
    this.codeMissing = false,
  });

  final TwoFactorChallenge challenge;

  /// The verification code was left empty.
  final bool codeMissing;

  /// The ticket expired or is locked after too many failed codes: it can no
  /// longer be used, and the user has to sign in again.
  bool get needsRestart =>
      requestError is TwoFactorTicketExpiredError ||
      requestError is TwoFactorLockedError;

  /// This prompt with the same challenge and a fresh status: anything not
  /// given is cleared.
  TwoFactorStep withStatus({
    bool busy = false,
    Object? requestError,
    bool codeMissing = false,
  }) => TwoFactorStep(
    url: url,
    instanceType: instanceType,
    proxyHeaders: proxyHeaders,
    clientCertificate: clientCertificate,
    ssoProviders: ssoProviders,
    appSso: appSso,
    challenge: challenge,
    busy: busy,
    requestError: requestError,
    codeMissing: codeMissing,
  );

  @override
  String toString() =>
      'TwoFactorStep(url: $url, $proxyHeaders, $clientCertificate, '
      'challenge: <redacted>, '
      'busy: $busy, requestError: $requestError, codeMissing: $codeMissing)';
}

/// Runs the connect flow: Instance URL check (which also finds the Instance
/// Type), sign-in with username and password or a pasted API Key or API
/// Token, and an optional two-factor verification. Holds no secrets beyond
/// the open 2FA prompt: passwords, tokens and codes are passed in per call,
/// and only [TwoFactorStep.challenge] keeps what the code is checked with
/// (on Paperless-ngx the password) while the prompt is open.
///
/// Once connected the flow rests on an idle [SignInStep] until the router
/// moves on to home.
class ConnectFlowController extends Notifier<ConnectFlowState> {
  @override
  ConnectFlowState build() => const UrlStep();

  ConnectionController get _connection =>
      ref.read(connectionControllerProvider.notifier);

  /// Checks the PKCS#12 file [pkcs12] the user picked, opened with
  /// [password], before anything is sent with it. Returns the Client
  /// Certificate, or null with [UrlStep.clientCertificateError] set when
  /// it cannot be used.
  Future<ClientCertificate?> checkClientCertificate(
    Uint8List pkcs12,
    String password,
  ) async {
    if (state is! UrlStep || state.busy) return null;
    state = const UrlStep(busy: true);
    try {
      final certificate = pkcs12.length > maxClientCertificateBytes
          ? throw const InvalidClientCertificateError(
              ClientCertificateProblem.unreadable,
            )
          : await ref.read(clientCertificateReaderProvider)(pkcs12, password);
      if (ref.mounted) state = const UrlStep();
      return certificate;
    } on InvalidClientCertificateError catch (e) {
      if (ref.mounted) state = UrlStep(clientCertificateError: e);
      return null;
    } on Object catch (e) {
      _logUnexpected('Client certificate check', e);
      if (ref.mounted) {
        state = const UrlStep(
          clientCertificateError: InvalidClientCertificateError(
            ClientCertificateProblem.unreadable,
          ),
        );
      }
      return null;
    }
  }

  /// Parses [input] and [proxyHeaders] (one `(name, value)` pair per row)
  /// and checks they reach a usable Instance, presenting
  /// [clientCertificate] in the handshake; moves to the sign-in step when
  /// they do. [allowLocalHttp] is the switch in the advanced sign-in
  /// options: it lets an `http://` address to a local host through.
  Future<void> submitUrl(
    String input, {
    bool allowLocalHttp = false,
    Iterable<(String, String)> proxyHeaders = const [],
    ClientCertificate? clientCertificate,
  }) async {
    if (state is! UrlStep || state.busy) return;
    final InstanceUrl url;
    try {
      url = InstanceUrl.parse(input, allowLocalHttp: allowLocalHttp);
    } on InstanceError catch (e) {
      state = UrlStep(urlError: e);
      return;
    }
    final ProxyHeaders headers;
    try {
      headers = ProxyHeaders.parse(proxyHeaders);
    } on InvalidProxyHeaderError catch (e) {
      state = UrlStep(proxyHeadersError: e);
      return;
    }

    state = const UrlStep(busy: true);
    try {
      final type = await _connection.checkInstance(
        url,
        proxyHeaders: headers,
        clientCertificate: clientCertificate,
      );
      var providers = const <NgxSsoProvider>[];
      AppSsoOffer? appSso;
      switch (type) {
        case InstanceType.paperlessNgx:
          providers = await _connection.fetchPaperlessNgxSsoProviders(
            url,
            proxyHeaders: headers,
            clientCertificate: clientCertificate,
          );
        case InstanceType.paperlessAi:
          final (offered, label) = await _connection.fetchPaperlessAiAppSso(
            url,
            proxyHeaders: headers,
            clientCertificate: clientCertificate,
          );
          if (offered) appSso = AppSsoOffer(label: label);
      }
      if (ref.mounted) {
        state = SignInStep(
          url: url,
          instanceType: type,
          proxyHeaders: headers,
          clientCertificate: clientCertificate,
          ssoProviders: providers,
          appSso: appSso,
        );
      }
    } on InstanceError catch (e) {
      if (ref.mounted) state = UrlStep(requestError: e);
    } on Object catch (e) {
      _logUnexpected('Instance check', e);
      if (ref.mounted) state = UrlStep(requestError: e);
    }
  }

  /// The user changed the typed URL, Proxy Headers or Client Certificate:
  /// an error about what was checked before no longer applies, so it goes
  /// until the next check.
  void urlEdited() {
    final current = state;
    if (current is! UrlStep || current.busy) return;
    if (current.urlError == null &&
        current.proxyHeadersError == null &&
        current.clientCertificateError == null &&
        current.requestError == null) {
      return;
    }
    state = const UrlStep();
  }

  /// Signs in with [username] (trimmed) and [password]. Connects, or opens
  /// the 2FA prompt when the Instance asks for a code. The password is
  /// never kept. Returns whether the Instance is now connected, even if
  /// the flow was disposed meanwhile.
  Future<bool> submitSignIn({
    required String username,
    required String password,
  }) async {
    final current = state;
    if (current is! SignInStep ||
        current.busy ||
        current.passwordSignInDisabled) {
      return false;
    }
    final name = username.trim();
    if (name.isEmpty || password.isEmpty) {
      state = current.withStatus(
        requestError: current.requestError,
        usernameMissing: name.isEmpty,
        passwordMissing: password.isEmpty,
      );
      return false;
    }

    state = current.withStatus(busy: true);
    try {
      final TwoFactorChallenge? challenge;
      switch (current.instanceType) {
        case InstanceType.paperlessAi:
          final result = await _connection.signIn(
            url: current.url,
            username: name,
            password: password,
            proxyHeaders: current.proxyHeaders,
            clientCertificate: current.clientCertificate,
          );
          challenge = switch (result) {
            SignInSuccess() => null,
            SignInTwoFactorRequired(:final ticket) => TicketChallenge(ticket),
          };
        case InstanceType.paperlessNgx:
          final connected = await _connection.signInToPaperlessNgx(
            url: current.url,
            username: name,
            password: password,
            proxyHeaders: current.proxyHeaders,
            clientCertificate: current.clientCertificate,
          );
          challenge = connected
              ? null
              : CredentialsChallenge(username: name, password: password);
      }
      if (ref.mounted) {
        state = challenge == null
            ? current.withStatus()
            : TwoFactorStep(
                url: current.url,
                instanceType: current.instanceType,
                proxyHeaders: current.proxyHeaders,
                clientCertificate: current.clientCertificate,
                ssoProviders: current.ssoProviders,
                appSso: current.appSso,
                challenge: challenge,
              );
      }
      return challenge == null;
    } on PasswordSignInDisabledError {
      // No password gets in here: go straight to the way that does.
      if (ref.mounted) {
        state = current.withStatus(
          method: SignInMethod.apiToken,
          passwordSignInDisabled: true,
        );
      }
      return false;
    } on InstanceError catch (e) {
      if (ref.mounted) state = current.withStatus(requestError: e);
      return false;
    } on Object catch (e) {
      _logUnexpected('Sign-in', e);
      if (ref.mounted) state = current.withStatus(requestError: e);
      return false;
    }
  }

  /// Verifies [code] (trimmed) against the open 2FA ticket and connects.
  /// Does nothing once the ticket [TwoFactorStep.needsRestart]. Returns
  /// whether the Instance is now connected, even if the flow was disposed
  /// meanwhile.
  Future<bool> submitTwoFactor(String code) async {
    final current = state;
    if (current is! TwoFactorStep || current.busy || current.needsRestart) {
      return false;
    }
    final trimmed = code.trim();
    if (trimmed.isEmpty) {
      state = current.withStatus(
        requestError: current.requestError,
        codeMissing: true,
      );
      return false;
    }

    state = current.withStatus(busy: true);
    try {
      switch (current.challenge) {
        case TicketChallenge(:final ticket):
          await _connection.verifyTwoFactor(
            url: current.url,
            ticket: ticket,
            code: trimmed,
            proxyHeaders: current.proxyHeaders,
            clientCertificate: current.clientCertificate,
          );
        case CredentialsChallenge(:final username, :final password):
          final connected = await _connection.signInToPaperlessNgx(
            url: current.url,
            username: username,
            password: password,
            code: trimmed,
            proxyHeaders: current.proxyHeaders,
            clientCertificate: current.clientCertificate,
          );
          // Asked for a code again although one was sent: a wrong code.
          if (!connected) throw const InvalidTwoFactorCodeError();
        case SsoSessionChallenge(:final sessionToken):
          await _connection.verifyPaperlessNgxSsoTwoFactor(
            url: current.url,
            sessionToken: sessionToken,
            code: trimmed,
            proxyHeaders: current.proxyHeaders,
            clientCertificate: current.clientCertificate,
          );
      }
      if (ref.mounted) {
        state = SignInStep(
          url: current.url,
          instanceType: current.instanceType,
          proxyHeaders: current.proxyHeaders,
          clientCertificate: current.clientCertificate,
          ssoProviders: current.ssoProviders,
          appSso: current.appSso,
        );
      }
      return true;
    } on InstanceError catch (e) {
      if (ref.mounted) state = current.withStatus(requestError: e);
      return false;
    } on Object catch (e) {
      _logUnexpected('Two-factor verification', e);
      if (ref.mounted) state = current.withStatus(requestError: e);
      return false;
    }
  }

  /// Signs in with a pasted API Key or API [token] (trimmed), which is
  /// checked before the Account is kept. Returns
  /// whether the Instance is now connected, even if the flow was disposed
  /// meanwhile.
  Future<bool> submitApiToken(String token) async {
    final current = state;
    if (current is! SignInStep || current.busy) return false;
    final trimmed = token.trim();
    if (trimmed.isEmpty) {
      state = current.withStatus(
        requestError: current.requestError,
        tokenMissing: true,
      );
      return false;
    }

    state = current.withStatus(busy: true);
    try {
      await _connection.connect(
        Credentials(
          url: current.url,
          apiKey: trimmed,
          instanceType: current.instanceType,
          proxyHeaders: current.proxyHeaders,
          clientCertificate: current.clientCertificate,
          keyOrigin: KeyOrigin.pasted,
        ),
      );
      if (ref.mounted) state = current.withStatus();
      return true;
    } on UnauthorizedError {
      // The pasted secret is the credential: say so, not that a stored key
      // stopped working.
      if (ref.mounted) {
        state = current.withStatus(
          requestError: switch (current.instanceType) {
            InstanceType.paperlessAi => const InvalidApiKeyError(),
            InstanceType.paperlessNgx => const InvalidApiTokenError(),
          },
        );
      }
      return false;
    } on InstanceError catch (e) {
      if (ref.mounted) state = current.withStatus(requestError: e);
      return false;
    } on Object catch (e) {
      _logUnexpected('API Key sign-in', e);
      if (ref.mounted) state = current.withStatus(requestError: e);
      return false;
    }
  }

  /// Signs in with single sign-on at [provider], one of the step's
  /// [InstanceCheckedStep.ssoProviders]: the provider's sign-in opens in
  /// the system browser. Connects, or opens the 2FA prompt when the
  /// Paperless-ngx user has two-factor sign-in. Closing the browser just
  /// ends the attempt. Returns whether the Instance is now connected, even
  /// if the flow was disposed meanwhile.
  Future<bool> submitSso(NgxSsoProvider provider) async {
    final current = state;
    if (current is! SignInStep ||
        current.busy ||
        !current.ssoProviders.contains(provider)) {
      return false;
    }
    state = current.withStatus(busy: true);
    try {
      final outcome = await _connection.signInToPaperlessNgxWithSso(
        url: current.url,
        provider: provider,
        proxyHeaders: current.proxyHeaders,
        clientCertificate: current.clientCertificate,
      );
      if (ref.mounted) {
        state = switch (outcome) {
          NgxSsoSignedIn() => current.withStatus(),
          NgxSsoTwoFactorRequired(:final sessionToken) => TwoFactorStep(
            url: current.url,
            instanceType: current.instanceType,
            proxyHeaders: current.proxyHeaders,
            clientCertificate: current.clientCertificate,
            ssoProviders: current.ssoProviders,
            appSso: current.appSso,
            challenge: SsoSessionChallenge(sessionToken),
          ),
        };
      }
      return outcome is NgxSsoSignedIn;
    } on SsoCancelledError {
      if (ref.mounted) state = current.withStatus();
      return false;
    } on InstanceError catch (e) {
      if (ref.mounted) state = current.withStatus(requestError: e);
      return false;
    } on Object catch (e) {
      _logUnexpected('Single sign-on', e);
      if (ref.mounted) state = current.withStatus(requestError: e);
      return false;
    }
  }

  /// Signs in to a Paperless-AI Instance that offers
  /// [InstanceCheckedStep.appSso]: its sign-in opens in the system
  /// browser. Closing the browser, or cancelling on the Instance's
  /// confirmation page, just ends the attempt; after a closed browser the
  /// step says how an admin allows the app. Returns whether the Instance
  /// is now connected, even if the flow was disposed meanwhile.
  Future<bool> submitAppSso() async {
    final current = state;
    if (current is! SignInStep || current.busy || current.appSso == null) {
      return false;
    }
    state = current.withStatus(busy: true);
    try {
      await _connection.signInToPaperlessAiWithSso(
        url: current.url,
        proxyHeaders: current.proxyHeaders,
        clientCertificate: current.clientCertificate,
      );
      if (ref.mounted) state = current.withStatus();
      return true;
    } on SsoCancelledError {
      if (ref.mounted) state = current.withStatus(appSsoHint: true);
      return false;
    } on InstanceError catch (e) {
      // Cancelled on the confirmation page of the Instance: no error.
      final cancelled =
          e is SsoProviderError &&
          e.code == 'access_denied' &&
          e.description == null;
      if (ref.mounted) {
        state = current.withStatus(requestError: cancelled ? null : e);
      }
      return false;
    } on Object catch (e) {
      _logUnexpected('Single sign-on', e);
      if (ref.mounted) state = current.withStatus(requestError: e);
      return false;
    }
  }

  /// Switches the sign-in step to [method], dropping its error.
  void useSignInMethod(SignInMethod method) {
    final current = state;
    if (current is! SignInStep || current.busy) return;
    if (method == SignInMethod.password && current.passwordSignInDisabled) {
      return;
    }
    state = current.withStatus(method: method);
  }

  /// Logs a failure that is no [InstanceError] by its type only: its text
  /// may carry what the user typed.
  void _logUnexpected(String step, Object error) {
    unawaited(
      ref
          .read(appLoggerProvider)
          .error('connect', '$step failed (${error.runtimeType})'),
    );
  }

  /// Closes the 2FA prompt, dropping its challenge, so the user can sign
  /// in again at the same Instance.
  void returnToCredentials() {
    final current = state;
    if (current is! TwoFactorStep || current.busy) return;
    state = SignInStep(
      url: current.url,
      instanceType: current.instanceType,
      proxyHeaders: current.proxyHeaders,
      clientCertificate: current.clientCertificate,
      ssoProviders: current.ssoProviders,
      appSso: current.appSso,
    );
  }

  /// Back to an empty URL step, dropping any 2FA challenge.
  void changeUrl() {
    if (state.busy) return;
    state = const UrlStep();
  }
}

/// Reads a picked PKCS#12 file with its password ([ClientCertificate.read]).
/// Tests override it, since the real one opens a loopback TLS server.
final clientCertificateReaderProvider =
    Provider<Future<ClientCertificate> Function(Uint8List, String)>(
      (ref) => ClientCertificate.read,
    );

final connectFlowControllerProvider =
    NotifierProvider.autoDispose<ConnectFlowController, ConnectFlowState>(
      ConnectFlowController.new,
    );
