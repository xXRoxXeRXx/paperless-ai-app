import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/instance_auth.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_url.dart';
import '../../../core/logging/app_log.dart';

/// The two stages the connect flow shows the user. The 2FA prompt is part
/// of [signIn].
enum ConnectStage { instanceUrl, signIn }

/// Where the connect flow stands. Each step carries only what it needs, so
/// a sign-in without a checked Instance URL, or a 2FA prompt without its
/// ticket, cannot be represented.
sealed class ConnectFlowState {
  const ConnectFlowState({this.busy = false, this.requestError});

  /// A request to the Instance is running; inputs are locked.
  final bool busy;

  /// Why the last request failed, if it did: an [InstanceError], or
  /// anything else that went wrong, such as the device's secure storage.
  final Object? requestError;

  ConnectStage get stage;
}

/// Step 1: the user types the Instance URL.
final class UrlStep extends ConnectFlowState {
  const UrlStep({super.busy, super.requestError, this.urlError});

  /// Why the typed URL was refused before anything was sent.
  final InstanceError? urlError;

  @override
  ConnectStage get stage => ConnectStage.instanceUrl;
}

/// A step after the Instance at [url] passed the check.
sealed class InstanceCheckedStep extends ConnectFlowState {
  const InstanceCheckedStep({
    required this.url,
    super.busy,
    super.requestError,
  });

  final InstanceUrl url;

  @override
  ConnectStage get stage => ConnectStage.signIn;
}

/// Step 2: the user signs in to the checked Instance at [url].
final class SignInStep extends InstanceCheckedStep {
  const SignInStep({
    required super.url,
    super.busy,
    super.requestError,
    this.usernameMissing = false,
    this.passwordMissing = false,
  });

  /// The username was left empty.
  final bool usernameMissing;

  /// The password was left empty.
  final bool passwordMissing;

  /// This step at the same Instance with a fresh status: anything not given
  /// is cleared.
  SignInStep withStatus({
    bool busy = false,
    Object? requestError,
    bool usernameMissing = false,
    bool passwordMissing = false,
  }) => SignInStep(
    url: url,
    busy: busy,
    requestError: requestError,
    usernameMissing: usernameMissing,
    passwordMissing: passwordMissing,
  );
}

/// Step 2, inline: the Instance at [url] asked for a two-factor code.
///
/// [ticket] is transient: it lives only in this state while the prompt is
/// open, is never persisted, and is dropped on every way out.
final class TwoFactorStep extends InstanceCheckedStep {
  const TwoFactorStep({
    required super.url,
    required this.ticket,
    super.busy,
    super.requestError,
    this.codeMissing = false,
  });

  final String ticket;

  /// The verification code was left empty.
  final bool codeMissing;

  /// The ticket expired or is locked after too many failed codes: it can no
  /// longer be used, and the user has to sign in again.
  bool get needsRestart =>
      requestError is TwoFactorTicketExpiredError ||
      requestError is TwoFactorLockedError;

  /// This prompt with the same ticket and a fresh status: anything not
  /// given is cleared.
  TwoFactorStep withStatus({
    bool busy = false,
    Object? requestError,
    bool codeMissing = false,
  }) => TwoFactorStep(
    url: url,
    ticket: ticket,
    busy: busy,
    requestError: requestError,
    codeMissing: codeMissing,
  );

  @override
  String toString() =>
      'TwoFactorStep(url: $url, ticket: <redacted>, busy: $busy, '
      'requestError: $requestError, codeMissing: $codeMissing)';
}

/// Runs the connect flow: Instance URL check, username/password sign-in,
/// and an optional two-factor verification. Holds no secrets: passwords
/// and codes are passed in per call, and the 2FA ticket lives only in
/// [TwoFactorStep] while the prompt is open.
///
/// Once connected the flow rests on an idle [SignInStep] until the router
/// moves on to home.
class ConnectFlowController extends Notifier<ConnectFlowState> {
  @override
  ConnectFlowState build() => const UrlStep();

  ConnectionController get _connection =>
      ref.read(connectionControllerProvider.notifier);

  /// Parses [input] and checks it reaches a usable Instance; moves to the
  /// sign-in step when it does.
  Future<void> submitUrl(String input) async {
    if (state is! UrlStep || state.busy) return;
    final InstanceUrl url;
    try {
      url = InstanceUrl.parse(input);
    } on InstanceError catch (e) {
      state = UrlStep(urlError: e);
      return;
    }

    state = const UrlStep(busy: true);
    try {
      await _connection.checkInstance(url);
      if (ref.mounted) state = SignInStep(url: url);
    } on InstanceError catch (e) {
      if (ref.mounted) state = UrlStep(requestError: e);
    } on Object catch (e) {
      _logUnexpected('Instance check', e);
      if (ref.mounted) state = UrlStep(requestError: e);
    }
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
    if (current is! SignInStep || current.busy) return false;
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
      final result = await _connection.signIn(
        url: current.url,
        username: name,
        password: password,
      );
      if (ref.mounted) {
        state = switch (result) {
          SignInSuccess() => current.withStatus(),
          SignInTwoFactorRequired(:final ticket) => TwoFactorStep(
            url: current.url,
            ticket: ticket,
          ),
        };
      }
      return result is SignInSuccess;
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
      await _connection.verifyTwoFactor(
        url: current.url,
        ticket: current.ticket,
        code: trimmed,
      );
      if (ref.mounted) state = SignInStep(url: current.url);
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

  /// Logs a failure that is no [InstanceError] by its type only: its text
  /// may carry what the user typed.
  void _logUnexpected(String step, Object error) {
    unawaited(
      ref
          .read(appLoggerProvider)
          .error('connect', '$step failed (${error.runtimeType})'),
    );
  }

  /// Closes the 2FA prompt, dropping its ticket, so the user can sign in
  /// again at the same Instance.
  void returnToCredentials() {
    final current = state;
    if (current is! TwoFactorStep || current.busy) return;
    state = SignInStep(url: current.url);
  }

  /// Back to an empty URL step, dropping any 2FA ticket.
  void changeUrl() {
    if (state.busy) return;
    state = const UrlStep();
  }
}

final connectFlowControllerProvider =
    NotifierProvider.autoDispose<ConnectFlowController, ConnectFlowState>(
      ConnectFlowController.new,
    );
