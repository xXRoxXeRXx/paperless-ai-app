import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/instance/instance_sign_in.dart';
import 'package:paperless_ai/core/instance/sso_browser.dart';
import 'package:paperless_ai/features/connect/presentation/connect_flow_controller.dart';

import '../../support/fake_app_log_store.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/fake_preference_store.dart';
import '../../support/fake_sso_browser.dart';
import '../../support/test_container.dart';

const _mfaUser = FakeNgxUser(
  id: 4,
  username: 'robin',
  password: 'another-secret-password',
  token: 'fedcba9876543210fedcba9876543210fedcba98',
  mfaCode: '246810',
);

/// What a sign-in needs only while it runs is never stored or logged.
void main() {
  late FakeCredentialStore store;
  late FakeAppLogStore logs;
  late FakePreferenceStore preferences;
  late ProviderContainer container;

  ConnectFlowController flow() =>
      container.read(connectFlowControllerProvider.notifier);
  ConnectFlowState state() => container.read(connectFlowControllerProvider);

  Future<void> start(
    HttpClientAdapter adapter,
    String url, {
    FakeSsoBrowser? browser,
  }) async {
    store = FakeCredentialStore();
    logs = FakeAppLogStore();
    preferences = FakePreferenceStore();
    container = testContainer(
      httpAdapter: adapter,
      store: store,
      logs: logs,
      preferences: preferences,
      overrides: [
        if (browser != null) ssoBrowserProvider.overrideWithValue(browser),
      ],
    );
    container.listen(connectFlowControllerProvider, (_, _) {});
    await flow().submitUrl(url);
  }

  void expectNowhere(Iterable<Object?> secrets) {
    expect(
      container.read(connectionControllerProvider).value,
      isA<Connected>(),
    );
    expect(logs.entries, isNotEmpty);
    final kept = [
      for (final a in store.accounts.accounts) jsonEncode(a.toJson()),
      for (final e in logs.entries) '${e.message} ${e.detail}',
      '${preferences.values}',
    ].join('\n');
    expect(secrets, isNotEmpty);
    for (final secret in secrets) {
      expect(secret, isA<String>().having((s) => s, 'secret', isNotEmpty));
      expect(kept, isNot(contains(secret! as String)));
    }
  }

  /// The value of [key] in the form or JSON body of every request.
  Iterable<Object?> sentAs(List<RequestOptions> requests, String key) => [
    for (final r in requests)
      if (r.data case final Map<Object?, Object?> body) ?body[key],
  ];

  test('Paperless-AI with password and two-factor code', () async {
    final instance = FakeInstance()..twoFactorRequired = true;
    await start(instance, FakeInstance.baseUrl);
    // A failed attempt of each is logged.
    await flow().submitSignIn(
      username: FakeInstance.validUsername,
      password: 'mistyped-password',
    );
    await flow().submitSignIn(
      username: FakeInstance.validUsername,
      password: FakeInstance.validPassword,
    );
    final ticket =
        ((state() as TwoFactorStep).challenge as TicketChallenge).ticket;
    await flow().submitTwoFactor('000999');
    await flow().submitTwoFactor(FakeInstance.validTwoFactorCode);

    expectNowhere([
      'mistyped-password',
      FakeInstance.validPassword,
      ticket,
      '000999',
      FakeInstance.validTwoFactorCode,
    ]);
  });

  test('Paperless-AI with single sign-on', () async {
    final instance = FakeInstance(version: '4.10.0')..appSso = true;
    final browser = FakeSsoBrowser(instance.authorizeApp);
    await start(instance, FakeInstance.baseUrl, browser: browser);
    await flow().submitAppSso();

    expectNowhere([
      ...sentAs(instance.requests, 'code'),
      ...sentAs(instance.requests, 'codeVerifier'),
      browser.opened.single.queryParameters['state'],
    ]);
  });

  test('Paperless-ngx with password and two-factor code', () async {
    await start(FakeNgxInstance(users: [_mfaUser]), FakeNgxInstance.baseUrl);
    await flow().submitSignIn(
      username: _mfaUser.username,
      password: _mfaUser.password,
    );
    await flow().submitTwoFactor('000999');
    await flow().submitTwoFactor(_mfaUser.mfaCode!);

    expectNowhere([_mfaUser.password, '000999', _mfaUser.mfaCode]);
  });

  test('Paperless-ngx with single sign-on and two-factor code', () async {
    final ngx =
        FakeNgxInstance(
            version: '3.0.0',
            apiVersions: {9, 10},
            users: [_mfaUser],
          )
          ..ssoProviders = [const FakeNgxSsoProvider()]
          ..ssoUser = _mfaUser;
    await start(
      ngx,
      FakeNgxInstance.baseUrl,
      browser: FakeSsoBrowser(ngx.authorize),
    );
    await flow().submitSso((state() as SignInStep).ssoProviders.single);
    final session =
        ((state() as TwoFactorStep).challenge as SsoSessionChallenge)
            .sessionToken;
    await flow().submitTwoFactor(_mfaUser.mfaCode!);

    final idTokens = [
      for (final token in sentAs(ngx.requests, 'token'))
        (token! as Map)['id_token'],
    ];
    expect(idTokens, hasLength(1));
    final verifiers = sentAs(ngx.requests, 'code_verifier');
    expect(verifiers, hasLength(1));
    expectNowhere([...idTokens, ...verifiers, session, _mfaUser.mfaCode]);
  });
}
