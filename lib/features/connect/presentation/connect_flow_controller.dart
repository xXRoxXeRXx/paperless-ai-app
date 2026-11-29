import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/instance_auth.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_url.dart';

/// Where the connect flow stands. Each step carries only what it needs, so
/// a sign-in without a checked Instance URL, or a 2FA prompt without its
/// ticket, cannot be represented.
sealed class ConnectFlowState {
  const ConnectFlowState({this.busy = false, this.requestError});

  /// A request to the Instance is running; inputs are locked.
  final bool busy;

  /// Why the last request to the Instance failed, if it did.
  final InstanceError? requestError;
}

/// Step 1: the user types the Instance URL.
final class UrlStep extends ConnectFlowState {
  const UrlStep({super.busy, super.requestError, this.urlError});

  /// Why the typed URL was refused before anything was sent.
  final InstanceError? urlError;
}

/// Step 2: the user signs in to the checked Instance at [url].
final class SignInStep extends ConnectFlowState {
  const SignInStep({
    required this.url,
    super.busy,
    super.requestError,
    this.usernameMissing = false,
    this.passwordMissing = false,
  });

  final InstanceUrl url;

  /// The username was left empty.
  final bool usernameMissing;

  /// The password was left empty.
  final bool passwordMissing;
}

/// Step 2, inline: the Instance at [url] asked for a two-factor code.
///
/// [ticket] is transient: it lives only in this state while the prompt is
/// open, is never persisted, and is dropped on every way out.
final class TwoFactorStep extends ConnectFlowState {
  const TwoFactorStep({
    required this.url,
    required this.ticket,
    super.busy,
    super.requestError,
    this.codeMissing = false,
  });

  final InstanceUrl url;
  final String ticket;

  /// The verification code was left empty.
  final bool codeMissing;

  /// The ticket expired or is locked after too many failed codes: it can no
  /// longer be used, and the user has to sign in again.
  bool get needsRestart =>
      requestError is TwoFactorTicketExpiredError ||
      requestError is TwoFactorLockedError;

  @override
  String toString() =>
      'TwoFactorStep(url: $url, ticket: <redacted>, busy: $busy, '
      'requestError: $requestError, codeMissing: $codeMissing)';
}

/// The Instance at [url] is connected; the router moves on to home.
final class ConnectFlowDone extends ConnectFlowState {
  const ConnectFlowDone({required this.url}) : super(busy: true);

  final InstanceUrl url;
}

/// Runs the connect flow: Instance URL check, username/password sign-in,
/// and an optional two-factor verification. Holds no secrets: passwords
/// and codes are passed in per call, and the 2FA ticket lives only in
/// [TwoFactorStep] while the prompt is open.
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
      if (!ref.mounted) return;
      state = SignInStep(url: url);
    } on InstanceError catch (e) {
      if (ref.mounted) state = UrlStep(requestError: e);
    }
  }

  /// Signs in with [username] (trimmed) and [password]. Connects and
  /// finishes the flow, or opens the 2FA prompt when the Instance asks for
  /// a code. The password is never kept. Returns whether the Instance is
  /// now connected, even if the flow was disposed meanwhile.
  Future<bool> submitSignIn({
    required String username,
    required String password,
  }) async {
    final current = state;
    if (current is! SignInStep || current.busy) return false;
    final url = current.url;
    final name = username.trim();
    if (name.isEmpty || password.isEmpty) {
      state = SignInStep(
        url: url,
        usernameMissing: name.isEmpty,
        passwordMissing: password.isEmpty,
      );
      return false;
    }

    state = SignInStep(url: url, busy: true);
    try {
      final result = await _connection.signIn(
        url: url,
        username: name,
        password: password,
      );
      final connected = result is SignInSuccess;
      if (!ref.mounted) return connected;
      state = switch (result) {
        SignInSuccess() => ConnectFlowDone(url: url),
        SignInTwoFactorRequired(:final ticket) => TwoFactorStep(
          url: url,
          ticket: ticket,
        ),
      };
      return connected;
    } on InstanceError catch (e) {
      if (ref.mounted) state = SignInStep(url: url, requestError: e);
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
    final TwoFactorStep(:url, :ticket) = current;
    final trimmed = code.trim();
    if (trimmed.isEmpty) {
      state = TwoFactorStep(url: url, ticket: ticket, codeMissing: true);
      return false;
    }

    state = TwoFactorStep(url: url, ticket: ticket, busy: true);
    try {
      await _connection.verifyTwoFactor(
        url: url,
        ticket: ticket,
        code: trimmed,
      );
      if (ref.mounted) state = ConnectFlowDone(url: url);
      return true;
    } on InstanceError catch (e) {
      if (ref.mounted) {
        state = TwoFactorStep(url: url, ticket: ticket, requestError: e);
      }
      return false;
    }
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
