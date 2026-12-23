import 'package:dio/dio.dart' show HttpClientAdapter;

import '../credentials/credentials.dart';
import 'instance_client.dart';
import 'instance_connection.dart';
import 'instance_error.dart';
import 'paperless_ngx_client.dart';
import 'paperless_ngx_sso.dart';

/// Builds the Instance client for the credentials of any stored Account,
/// the active one or not, or, before sign-in, for the settings an Instance
/// is reached with. Each gets its own HTTP adapter (which presents the
/// Client Certificate).
///
/// Plain Dart, without Riverpod, so code that runs without the UI (a
/// background isolate) can build one from the same seams `main` sets up.
/// A client built here talks only to the Instance it was built for (ADR
/// 0003); whoever builds one closes it.
class InstanceClientFactory {
  const InstanceClientFactory({
    required this.httpAdapters,
    this.onError,
    this.now,
  });

  /// The HTTP seam: makes the adapter of each new client.
  final InstanceHttpAdapterFactory httpAdapters;

  /// Called with every error of a request that is not quiet.
  final void Function(String method, String path, InstanceError error)? onError;

  /// The clock the clients read a `Retry-After` against.
  final DateTime Function()? now;

  /// A connection for [credentials], with the client of their Instance
  /// Type. Close it when done.
  InstanceConnection connect(Credentials credentials) =>
      switch (credentials.instanceType) {
        InstanceType.paperlessAi => PaperlessAiConnection(
          paperlessAi(credentials),
        ),
        InstanceType.paperlessNgx => PaperlessNgxConnection(
          paperlessNgx(credentials),
        ),
      };

  /// A Paperless-AI client for [credentials]. Close it when done.
  InstanceClient paperlessAi(Credentials credentials) =>
      InstanceClient.forCredentials(
        credentials,
        httpAdapter: _adapterFor(credentials.connectionSettings),
        onError: onError,
        now: now,
      );

  /// A Paperless-ngx client for [credentials]. Close it when done.
  PaperlessNgxClient paperlessNgx(Credentials credentials) =>
      PaperlessNgxClient.forCredentials(
        credentials,
        httpAdapter: _adapterFor(credentials.connectionSettings),
        onError: onError,
        now: now,
      );

  /// A Paperless-AI client without an API Key, for the Instance reached
  /// with [settings]. Close it when done.
  InstanceClient paperlessAiAt(ConnectionSettings settings) => InstanceClient(
    url: settings.url,
    proxyHeaders: settings.proxyHeaders,
    httpAdapter: _adapterFor(settings),
    onError: onError,
    now: now,
  );

  /// A Paperless-ngx client without an API Token, for the Instance reached
  /// with [settings]. Close it when done.
  PaperlessNgxClient paperlessNgxAt(ConnectionSettings settings) =>
      PaperlessNgxClient(
        url: settings.url,
        proxyHeaders: settings.proxyHeaders,
        httpAdapter: _adapterFor(settings),
        onError: onError,
        now: now,
      );

  /// The headless sign-in API of the Paperless-ngx Instance reached with
  /// [settings]. Close it when done.
  PaperlessNgxHeadless paperlessNgxHeadless(ConnectionSettings settings) =>
      PaperlessNgxHeadless(
        url: settings.url,
        proxyHeaders: settings.proxyHeaders,
        httpAdapter: _adapterFor(settings),
        onError: onError,
      );

  HttpClientAdapter? _adapterFor(ConnectionSettings settings) => httpAdapters(
    settings.clientCertificate,
    plainHttp: settings.url.isPlainHttp,
  );
}
