import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credentials.dart' show KeyOrigin;
import 'package:paperless_ai/core/instance/client_certificate.dart';
import 'package:paperless_ai/core/instance/instance_type.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/proxy_headers.dart';
import 'package:paperless_ai/features/connect/presentation/connect_flow_controller.dart';

import '../../support/client_certificates.dart';
import '../../support/fake_app_log_store.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_container.dart';

void main() {
  late FakeInstance instance;
  late FakeCredentialStore store;
  late FakeAppLogStore logs;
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

  /// The step ended idle with [error] shown, and the failure is logged
  /// by its type only.
  void expectFailedWith(Object error) {
    expect(
      state(),
      isA<ConnectFlowState>()
          .having((s) => s.busy, 'busy', isFalse)
          .having((s) => s.requestError, 'requestError', same(error)),
    );
    final logged = logs.entries.last;
    expect(logged.tag, 'connect');
    expect(logged.message, contains('${error.runtimeType}'));
  }

  final storageFailure = PlatformException(
    code: 'storage',
    message: 'Keystore unavailable',
  );

  setUp(() {
    instance = FakeInstance();
    store = FakeCredentialStore();
    logs = FakeAppLogStore();
    container = testContainer(instance: instance, store: store, logs: logs);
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

    test('local http is refused until it is allowed', () async {
      await flow().submitUrl('http://192.168.1.5');

      expect(
        state(),
        isA<UrlStep>().having(
          (s) => s.urlError,
          'urlError',
          isA<LocalHttpNotAllowedError>(),
        ),
      );
      expect(instance.requests, isEmpty);
    });

    test('allowed local http is checked and moves on to sign-in', () async {
      await flow().submitUrl('http://192.168.1.5', allowLocalHttp: true);

      expect(
        state(),
        isA<SignInStep>().having(
          (s) => s.url.toString(),
          'url',
          'http://192.168.1.5',
        ),
      );
      expect(instance.requests.first.uri.scheme, 'http');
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

    test(
      'editing the URL clears an error about the one checked before',
      () async {
        instance.notPaperlessAi = true;
        await flow().submitUrl(FakeInstance.baseUrl);
        expect(state().requestError, isNotNull);

        flow().urlEdited();
        expect(
          state(),
          isA<UrlStep>()
              .having((s) => s.requestError, 'requestError', isNull)
              .having((s) => s.urlError, 'urlError', isNull),
        );

        await flow().submitUrl('not a url');
        expect((state() as UrlStep).urlError, isNotNull);
        flow().urlEdited();
        expect((state() as UrlStep).urlError, isNull);
      },
    );

    test('editing the URL while it is checked changes nothing', () async {
      final pending = flow().submitUrl(FakeInstance.baseUrl);
      flow().urlEdited();

      expect(state(), isA<UrlStep>().having((s) => s.busy, 'busy', isTrue));
      await pending;
      expect(state(), isA<SignInStep>());
    });

    test('a corrected URL clears the earlier error', () async {
      await flow().submitUrl('not a url');
      await flow().submitUrl(FakeInstance.baseUrl);

      expect(state(), isA<SignInStep>());
    });

    test('an unexpected failure ends busy and shows an error', () async {
      final failure = StateError('unexpected');
      var checks = 0;
      container = testContainer(
        instance: instance,
        logs: logs,
        overrides: [
          connectionControllerProvider.overrideWith(
            () => _FailingCheck(failure, onCheck: () => checks++),
          ),
        ],
      );
      container.listen(connectFlowControllerProvider, (_, _) {});

      await flow().submitUrl(FakeInstance.baseUrl);

      expect(state(), isA<UrlStep>());
      expectFailedWith(failure);
      // The user can try again.
      await flow().submitUrl(FakeInstance.baseUrl);
      expect(checks, 2);
    });
  });

  group('Client Certificate', () {
    test('a picked file with the right password is checked and handed '
        'back, before anything is sent', () async {
      final certificate = await flow().checkClientCertificate(
        pkcs12Fixture(),
        testCertificatePassword,
      );

      expect(certificate?.subject, testCertificateSubject);
      expect(
        state(),
        isA<UrlStep>()
            .having((s) => s.busy, 'busy', isFalse)
            .having((s) => s.clientCertificateError, 'error', isNull),
      );
      expect(instance.requests, isEmpty);
    });

    test('a wrong password is said in the form, and the advanced options '
        'open', () async {
      final certificate = await flow().checkClientCertificate(
        pkcs12Fixture(),
        'wrong',
      );

      expect(certificate, isNull);
      expect(
        state(),
        isA<UrlStep>()
            .having(
              (s) => s.clientCertificateError?.problem,
              'problem',
              ClientCertificateProblem.wrongPassword,
            )
            .having(
              (s) => s.pointsToAdvancedOptions,
              'pointsToAdvancedOptions',
              isTrue,
            ),
      );
      expect(instance.requests, isEmpty);

      flow().urlEdited();
      expect((state() as UrlStep).clientCertificateError, isNull);
    });

    test('a file far too large for a certificate is refused unread', () async {
      var read = false;
      container = testContainer(
        instance: instance,
        overrides: [
          clientCertificateReaderProvider.overrideWithValue((_, _) {
            read = true;
            throw StateError('not read');
          }),
        ],
      );
      container.listen(connectFlowControllerProvider, (_, _) {});

      final certificate = await flow().checkClientCertificate(
        Uint8List(maxClientCertificateBytes + 1),
        '',
      );

      expect(certificate, isNull);
      expect(read, isFalse);
      expect(
        (state() as UrlStep).clientCertificateError?.problem,
        ClientCertificateProblem.unreadable,
      );
    });

    test('goes with the check and the sign-in, and is kept with the '
        'Account', () async {
      final certificate = await testClientCertificate();

      await flow().submitUrl(
        FakeInstance.baseUrl,
        clientCertificate: certificate,
      );
      expect(
        state(),
        isA<SignInStep>().having(
          (s) => s.clientCertificate,
          'clientCertificate',
          same(certificate),
        ),
      );
      await flow().submitSignIn(
        username: FakeInstance.validUsername,
        password: FakeInstance.validPassword,
      );

      expectConnectedAndIdle();
      expect(store.stored!.clientCertificate, same(certificate));
    });

    test('also through the 2FA prompt', () async {
      final certificate = await testClientCertificate();
      instance.twoFactorRequired = true;

      await flow().submitUrl(
        FakeInstance.baseUrl,
        clientCertificate: certificate,
      );
      await flow().submitSignIn(
        username: FakeInstance.validUsername,
        password: FakeInstance.validPassword,
      );
      expect(
        state(),
        isA<TwoFactorStep>().having(
          (s) => s.clientCertificate,
          'clientCertificate',
          same(certificate),
        ),
      );
      await flow().submitTwoFactor(FakeInstance.validTwoFactorCode);

      expectConnectedAndIdle();
      expect(store.stored!.clientCertificate, same(certificate));
    });

    test('a server asking for a certificate points to the advanced '
        'options', () async {
      container = testContainer(
        instance: instance,
        logs: logs,
        overrides: [
          connectionControllerProvider.overrideWith(
            () => _FailingCheck(
              const ClientCertificateRequiredError(),
              onCheck: () {},
            ),
          ),
        ],
      );
      container.listen(connectFlowControllerProvider, (_, _) {});

      await flow().submitUrl(FakeInstance.baseUrl);

      expect(
        state(),
        isA<UrlStep>()
            .having(
              (s) => s.requestError,
              'requestError',
              isA<ClientCertificateRequiredError>(),
            )
            .having(
              (s) => s.pointsToAdvancedOptions,
              'pointsToAdvancedOptions',
              isTrue,
            ),
      );
    });
  });

  group('Proxy Headers', () {
    const proxyHeader = ('X-Proxy-Auth', 'Basic YWxpY2U6c2VjcmV0');

    test('a redirect from a proxy points to the advanced options', () async {
      instance.proxyHeader = proxyHeader;

      await flow().submitUrl(FakeInstance.baseUrl);

      expect(
        state(),
        isA<UrlStep>()
            .having(
              (s) => s.requestError,
              'requestError',
              isA<NotPaperlessAiError>().having(
                (e) => e.redirected,
                'redirected',
                isTrue,
              ),
            )
            .having(
              (s) => s.pointsToAdvancedOptions,
              'pointsToAdvancedOptions',
              isTrue,
            ),
      );
    });

    test('go with the check, the sign-in and every request after, and are '
        'kept with the Account', () async {
      instance.proxyHeader = proxyHeader;

      await flow().submitUrl(
        FakeInstance.baseUrl,
        proxyHeaders: [proxyHeader, ('', '')],
      );
      expect(
        state(),
        isA<SignInStep>().having((s) => s.proxyHeaders.names, 'proxyHeaders', [
          'X-Proxy-Auth',
        ]),
      );
      await flow().submitSignIn(
        username: FakeInstance.validUsername,
        password: FakeInstance.validPassword,
      );

      expectConnectedAndIdle();
      expect(instance.requests, isNotEmpty);
      for (final request in instance.requests) {
        expect(request.headers['X-Proxy-Auth'], proxyHeader.$2);
      }
      expect(store.stored!.proxyHeaders.headers, {
        'X-Proxy-Auth': proxyHeader.$2,
      });
    });

    test('also through the 2FA prompt', () async {
      instance.proxyHeader = proxyHeader;
      instance.twoFactorRequired = true;

      await flow().submitUrl(FakeInstance.baseUrl, proxyHeaders: [proxyHeader]);
      await flow().submitSignIn(
        username: FakeInstance.validUsername,
        password: FakeInstance.validPassword,
      );
      expect(
        state(),
        isA<TwoFactorStep>().having(
          (s) => s.proxyHeaders.isNotEmpty,
          'proxyHeaders',
          isTrue,
        ),
      );
      await flow().submitTwoFactor(FakeInstance.validTwoFactorCode);

      expectConnectedAndIdle();
      expect(store.stored!.proxyHeaders.names, ['X-Proxy-Auth']);
    });

    test('that cannot be sent stay on the URL step before anything is sent, '
        'until edited', () async {
      await flow().submitUrl(
        FakeInstance.baseUrl,
        proxyHeaders: [('Authorization', 'Basic abc')],
      );

      expect(
        state(),
        isA<UrlStep>()
            .having(
              (s) => s.proxyHeadersError?.problem,
              'problem',
              ProxyHeaderProblem.reservedName,
            )
            .having(
              (s) => s.pointsToAdvancedOptions,
              'pointsToAdvancedOptions',
              isTrue,
            ),
      );
      expect(instance.requests, isEmpty);

      flow().urlEdited();
      expect((state() as UrlStep).proxyHeadersError, isNull);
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
            .having(
              (s) => (s.challenge as TicketChallenge).ticket,
              'ticket',
              isNotEmpty,
            )
            .having((s) => s.needsRestart, 'needsRestart', isFalse),
      );
      expect(
        container.read(connectionControllerProvider).value,
        isA<Disconnected>(),
      );
    });

    test('an unexpected failure ends busy and shows an error', () async {
      store.writeError = storageFailure;

      expect(await signIn(), isFalse);

      expect(state(), isA<SignInStep>());
      expectFailedWith(storageFailure);
      store.writeError = null;
      expect(await signIn(), isTrue);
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

  group('pasted API Key on Paperless-AI', () {
    setUp(() async => reachSignIn());

    test('a valid key connects without username and password', () async {
      flow().useSignInMethod(SignInMethod.apiToken);

      expect(
        await flow().submitApiToken('  ${FakeInstance.validKey}  '),
        isTrue,
      );

      expectConnectedAndIdle();
      expect(store.stored!.apiKey, FakeInstance.validKey);
      expect(store.stored!.instanceType, InstanceType.paperlessAi);
      expect(store.stored!.keyOrigin, KeyOrigin.pasted);
      expect(
        instance.requests.where((r) => r.uri.path == '/api/auth/token'),
        isEmpty,
      );
    });

    test('an empty key is flagged before sending', () async {
      flow().useSignInMethod(SignInMethod.apiToken);
      final requestsBefore = instance.requests.length;

      expect(await flow().submitApiToken('  '), isFalse);

      expect(
        state(),
        isA<SignInStep>().having((s) => s.tokenMissing, 'tokenMissing', isTrue),
      );
      expect(instance.requests, hasLength(requestsBefore));
    });

    test('a key the Instance does not accept is named as an API Key', () async {
      flow().useSignInMethod(SignInMethod.apiToken);

      expect(await flow().submitApiToken('pai_wrong_key'), isFalse);

      expect(
        state(),
        isA<SignInStep>().having(
          (s) => s.requestError,
          'requestError',
          isA<InvalidApiKeyError>(),
        ),
      );
      expect(store.stored, isNull);
    });

    test('disabled password sign-in switches to the API Key and stays '
        'there', () async {
      instance.passwordLoginEnabled = false;

      expect(await signIn(), isFalse);

      expect(
        state(),
        isA<SignInStep>()
            .having((s) => s.method, 'method', SignInMethod.apiToken)
            .having(
              (s) => s.passwordSignInDisabled,
              'passwordSignInDisabled',
              isTrue,
            )
            .having((s) => s.requestError, 'requestError', isNull)
            .having((s) => s.busy, 'busy', isFalse),
      );

      flow().useSignInMethod(SignInMethod.password);
      expect((state() as SignInStep).method, SignInMethod.apiToken);
      final requestsBefore = instance.requests.length;
      expect(await signIn(), isFalse);
      expect(instance.requests, hasLength(requestsBefore));

      await flow().submitApiToken('pai_wrong_key');
      expect(
        state(),
        isA<SignInStep>()
            .having(
              (s) => s.passwordSignInDisabled,
              'passwordSignInDisabled',
              isTrue,
            )
            .having(
              (s) => s.requestError,
              'requestError',
              isA<InvalidApiKeyError>(),
            ),
      );
      expect(await flow().submitApiToken(FakeInstance.validKey), isTrue);
      expectConnectedAndIdle();
    });

    test('changing the URL forgets that password sign-in is off', () async {
      instance.passwordLoginEnabled = false;
      await signIn();

      flow().changeUrl();
      await reachSignIn();

      expect(
        state(),
        isA<SignInStep>()
            .having((s) => s.method, 'method', SignInMethod.password)
            .having(
              (s) => s.passwordSignInDisabled,
              'passwordSignInDisabled',
              isFalse,
            ),
      );
    });
  });

  group('2FA step', () {
    late String ticket;

    setUp(() async {
      instance.twoFactorRequired = true;
      await reachSignIn();
      await signIn();
      ticket = ((state() as TwoFactorStep).challenge as TicketChallenge).ticket;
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
            .having(
              (s) => (s.challenge as TicketChallenge).ticket,
              'ticket',
              ticket,
            ),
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
        isA<TwoFactorStep>().having(
          (s) => (s.challenge as TicketChallenge).ticket,
          'ticket',
          isNot(ticket),
        ),
      );
    });

    test('going back from the prompt returns to sign-in', () async {
      flow().returnToCredentials();

      expect(state(), isA<SignInStep>());
    });

    test('an unexpected failure ends busy and shows an error', () async {
      store.writeError = storageFailure;

      expect(
        await flow().submitTwoFactor(FakeInstance.validTwoFactorCode),
        isFalse,
      );

      expect(state(), isA<TwoFactorStep>());
      expectFailedWith(storageFailure);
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

/// A connection whose Instance check fails with [failure], which is no
/// [InstanceError].
class _FailingCheck extends ConnectionController {
  _FailingCheck(this.failure, {required this.onCheck});

  final Object failure;
  final void Function() onCheck;

  @override
  Future<InstanceType> checkInstance(
    InstanceUrl url, {
    ProxyHeaders proxyHeaders = ProxyHeaders.none,
    ClientCertificate? clientCertificate,
  }) async {
    onCheck();
    throw failure;
  }
}
