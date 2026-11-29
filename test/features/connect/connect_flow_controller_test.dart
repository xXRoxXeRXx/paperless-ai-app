import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/connect/presentation/connect_flow_controller.dart';

import '../../support/fake_instance.dart';
import '../../support/test_container.dart';

void main() {
  late FakeInstance instance;
  late ProviderContainer container;

  ConnectFlowState state() => container.read(connectFlowControllerProvider);
  ConnectFlowController flow() =>
      container.read(connectFlowControllerProvider.notifier);

  /// Connected, with the flow back on an idle sign-in step (no ticket, no
  /// lock) until the router moves on to home.
  void expectConnectedAndIdle() {
    expect(
      state(),
      isA<SignInStep>()
          .having((s) => s.busy, 'busy', isFalse)
          .having((s) => s.requestError, 'requestError', isNull),
    );
    expect(
      container.read(connectionControllerProvider).value,
      isA<Connected>(),
    );
  }

  setUp(() {
    instance = FakeInstance();
    container = testContainer(instance: instance);
    // Keep the auto-disposed flow alive like a mounted screen does.
    container.listen(connectFlowControllerProvider, (_, _) {});
  });

  group('URL step', () {
    test('starts on the URL step', () {
      expect(
        state(),
        isA<UrlStep>().having(
          (s) => s.stage,
          'stage',
          ConnectStage.instanceUrl,
        ),
      );
    });

    test('an invalid URL stays on the URL step with a typed error', () async {
      await flow().submitUrl('not a url');

      expect(
        state(),
        isA<UrlStep>().having(
          (s) => s.urlError,
          'urlError',
          isA<InvalidUrlError>(),
        ),
      );
      expect(instance.requests, isEmpty);
    });

    test('plain http is refused before anything is sent', () async {
      await flow().submitUrl('http://fake.instance');

      expect(
        state(),
        isA<UrlStep>().having(
          (s) => s.urlError,
          'urlError',
          isA<InsecureUrlError>(),
        ),
      );
      expect(instance.requests, isEmpty);
    });

    test(
      'a reachable Instance moves on to sign-in with the checked URL',
      () async {
        await flow().submitUrl(FakeInstance.baseUrl);

        expect(
          state(),
          isA<SignInStep>()
              .having(
                (s) => s.url,
                'url',
                InstanceUrl.parse(FakeInstance.baseUrl),
              )
              .having((s) => s.busy, 'busy', isFalse),
        );
      },
    );

    test('is busy while the Instance is checked', () async {
      final pending = flow().submitUrl(FakeInstance.baseUrl);

      expect(state(), isA<UrlStep>().having((s) => s.busy, 'busy', isTrue));
      await pending;
    });

    test(
      'an unreachable Instance stays on the URL step with the error',
      () async {
        instance.notPaperlessAi = true;

        await flow().submitUrl(FakeInstance.baseUrl);

        expect(
          state(),
          isA<UrlStep>()
              .having(
                (s) => s.requestError,
                'requestError',
                isA<NotPaperlessAiError>(),
              )
              .having((s) => s.urlError, 'urlError', isNull)
              .having((s) => s.busy, 'busy', isFalse),
        );
      },
    );

    test('a corrected URL clears the earlier error', () async {
      await flow().submitUrl('not a url');
      await flow().submitUrl(FakeInstance.baseUrl);

      expect(state(), isA<SignInStep>());
    });
  });

  Future<void> reachSignIn() => flow().submitUrl(FakeInstance.baseUrl);

  Future<bool> signIn({
    String username = FakeInstance.validUsername,
    String password = FakeInstance.validPassword,
  }) => flow().submitSignIn(username: username, password: password);

  group('sign-in step', () {
    setUp(() async => reachSignIn());

    test('is in the sign-in stage', () {
      expect(state().stage, ConnectStage.signIn);
    });

    test('empty fields keep the last sign-in error visible', () async {
      await signIn(password: 'wrong');

      await signIn(password: '');

      expect(
        state(),
        isA<SignInStep>()
            .having((s) => s.passwordMissing, 'passwordMissing', isTrue)
            .having(
              (s) => s.requestError,
              'requestError',
              isA<InvalidCredentialsError>(),
            ),
      );
    });

    test('empty username and password are flagged before sending', () async {
      final requestsBefore = instance.requests.length;

      await signIn(username: '  ', password: '');

      expect(
        state(),
        isA<SignInStep>()
            .having((s) => s.usernameMissing, 'usernameMissing', isTrue)
            .having((s) => s.passwordMissing, 'passwordMissing', isTrue),
      );
      expect(instance.requests, hasLength(requestsBefore));
    });

    test('valid credentials connect and finish the flow', () async {
      expect(
        await signIn(username: '  ${FakeInstance.validUsername}  '),
        isTrue,
      );

      expectConnectedAndIdle();
      expect(
        await container.read(connectionControllerProvider.future),
        isA<Connected>(),
      );
    });

    test('wrong credentials stay on sign-in with the error', () async {
      await signIn(password: 'wrong');

      expect(
        state(),
        isA<SignInStep>()
            .having(
              (s) => s.requestError,
              'requestError',
              isA<InvalidCredentialsError>(),
            )
            .having((s) => s.busy, 'busy', isFalse)
            .having((s) => s.usernameMissing, 'usernameMissing', isFalse),
      );
    });

    test('a 2FA challenge opens the 2FA prompt with its ticket', () async {
      instance.twoFactorRequired = true;

      await signIn();

      expect(
        state(),
        isA<TwoFactorStep>()
            .having(
              (s) => s.url,
              'url',
              InstanceUrl.parse(FakeInstance.baseUrl),
            )
            .having((s) => s.ticket, 'ticket', isNotEmpty)
            .having((s) => s.needsRestart, 'needsRestart', isFalse),
      );
      expect(
        container.read(connectionControllerProvider).value,
        isA<Disconnected>(),
      );
    });

    test('sign-in sent twice while busy signs in once', () async {
      final first = signIn();
      final second = signIn();
      flow().changeUrl();

      expect(await second, isFalse);
      expect(await first, isTrue);
      expect(
        instance.requests.where(
          (r) => r.method == 'POST' && r.uri.path == '/api/auth/token',
        ),
        hasLength(1),
      );
    });

    test('a 2FA challenge does not count as connected', () async {
      instance.twoFactorRequired = true;

      expect(await signIn(), isFalse);
    });

    test('changing the URL returns to an empty URL step', () async {
      await signIn(password: 'wrong');

      flow().changeUrl();

      expect(
        state(),
        isA<UrlStep>()
            .having((s) => s.requestError, 'requestError', isNull)
            .having((s) => s.urlError, 'urlError', isNull),
      );
    });
  });

  group('2FA step', () {
    late String ticket;

    setUp(() async {
      instance.twoFactorRequired = true;
      await reachSignIn();
      await signIn();
      ticket = (state() as TwoFactorStep).ticket;
    });

    test('stays in the sign-in stage', () {
      expect(state().stage, ConnectStage.signIn);
    });

    test('an empty code keeps the last verification error visible', () async {
      await flow().submitTwoFactor('000000');

      await flow().submitTwoFactor('');

      expect(
        state(),
        isA<TwoFactorStep>()
            .having((s) => s.codeMissing, 'codeMissing', isTrue)
            .having(
              (s) => s.requestError,
              'requestError',
              isA<InvalidTwoFactorCodeError>(),
            ),
      );
    });

    test('an empty code is flagged before sending', () async {
      final requestsBefore = instance.requests.length;

      await flow().submitTwoFactor('  ');

      expect(
        state(),
        isA<TwoFactorStep>()
            .having((s) => s.codeMissing, 'codeMissing', isTrue)
            .having((s) => s.ticket, 'ticket', ticket),
      );
      expect(instance.requests, hasLength(requestsBefore));
    });

    test('a valid code connects and drops the ticket', () async {
      await flow().submitTwoFactor(' ${FakeInstance.validTwoFactorCode} ');

      expectConnectedAndIdle();
      expect(
        container.read(connectionControllerProvider).value,
        isA<Connected>(),
      );
    });

    test('a wrong code keeps the prompt open for another try', () async {
      await flow().submitTwoFactor('000000');

      expect(
        state(),
        isA<TwoFactorStep>()
            .having(
              (s) => s.requestError,
              'requestError',
              isA<InvalidTwoFactorCodeError>(),
            )
            .having((s) => s.needsRestart, 'needsRestart', isFalse)
            .having((s) => s.busy, 'busy', isFalse),
      );

      await flow().submitTwoFactor(FakeInstance.validTwoFactorCode);

      expectConnectedAndIdle();
    });

    test(
      'an expired ticket needs a restart and refuses further codes',
      () async {
        instance.twoFactorTicketExpired = true;
        await flow().submitTwoFactor(FakeInstance.validTwoFactorCode);

        expect(
          state(),
          isA<TwoFactorStep>()
              .having(
                (s) => s.requestError,
                'requestError',
                isA<TwoFactorTicketExpiredError>(),
              )
              .having((s) => s.needsRestart, 'needsRestart', isTrue),
        );

        final requestsBefore = instance.requests.length;
        await flow().submitTwoFactor(FakeInstance.validTwoFactorCode);
        expect(instance.requests, hasLength(requestsBefore));
      },
    );

    test('a lockout needs a restart', () async {
      instance.twoFactorMaxAttempts = 1;

      await flow().submitTwoFactor('000000');

      expect(
        state(),
        isA<TwoFactorStep>()
            .having(
              (s) => s.requestError,
              'requestError',
              isA<TwoFactorLockedError>(),
            )
            .having((s) => s.needsRestart, 'needsRestart', isTrue),
      );
    });

    test('returning to credentials drops the ticket and the error', () async {
      instance.twoFactorTicketExpired = true;
      await flow().submitTwoFactor(FakeInstance.validTwoFactorCode);

      flow().returnToCredentials();

      expect(
        state(),
        isA<SignInStep>()
            .having(
              (s) => s.url,
              'url',
              InstanceUrl.parse(FakeInstance.baseUrl),
            )
            .having((s) => s.requestError, 'requestError', isNull),
      );

      instance.twoFactorTicketExpired = false;
      await signIn();
      expect(
        state(),
        isA<TwoFactorStep>().having((s) => s.ticket, 'ticket', isNot(ticket)),
      );
    });

    test('going back from the prompt returns to sign-in', () async {
      flow().returnToCredentials();

      expect(state(), isA<SignInStep>());
    });

    test('a code sent twice while busy is verified once', () async {
      final first = flow().submitTwoFactor(FakeInstance.validTwoFactorCode);
      final second = flow().submitTwoFactor(FakeInstance.validTwoFactorCode);
      flow().returnToCredentials();
      flow().changeUrl();

      expect(await first, isTrue);
      expect(await second, isFalse);
      expectConnectedAndIdle();
    });

    test('changing the URL drops the ticket', () async {
      flow().changeUrl();

      expect(state(), isA<UrlStep>());
    });
  });
}
