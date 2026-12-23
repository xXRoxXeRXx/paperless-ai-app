import '../credentials/credentials.dart';
import 'instance_client.dart';
import 'instance_connection.dart';
import 'instance_error.dart';
import 'paperless_ngx_client.dart';

/// Builds the Instance client for the credentials of any stored Account,
/// the active one or not, each with its own HTTP adapter (which presents
/// that Account's Client Certificate).
///
/// Plain Dart, without Riverpod, so code that runs without the UI (a
/// background isolate) can build one from the same seams `main` sets up.
/// A client built here talks only to the Instance in its credentials (ADR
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
        httpAdapter: httpAdapters(
          credentials.clientCertificate,
          plainHttp: credentials.url.isPlainHttp,
        ),
        onError: onError,
        now: now,
      );

  /// A Paperless-ngx client for [credentials]. Close it when done.
  PaperlessNgxClient paperlessNgx(Credentials credentials) =>
      PaperlessNgxClient.forCredentials(
        credentials,
        httpAdapter: httpAdapters(
          credentials.clientCertificate,
          plainHttp: credentials.url.isPlainHttp,
        ),
        onError: onError,
        now: now,
      );
}
