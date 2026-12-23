import 'instance_client.dart';
import 'instance_error.dart';
import 'paperless_ngx_client.dart';

/// The typed client of one Account's Instance, one case per Instance Type.
///
/// Whoever needs an adapter for the Instance Type (ADR 0003) chooses it by
/// an exhaustive `switch` over this, so the compiler finds every place a
/// new Instance Type has to be handled. The clients share no interface:
/// their paging, streaming and downloads differ.
sealed class InstanceConnection {
  const InstanceConnection();

  /// The missing permissions and refusals the client's requests met.
  Stream<InstanceError> get permissionErrors;

  /// Closes the client; the connection is unusable afterwards.
  void close();
}

/// A connection to a Paperless-AI Instance.
final class PaperlessAiConnection extends InstanceConnection {
  const PaperlessAiConnection(this.client);

  final InstanceClient client;

  @override
  Stream<InstanceError> get permissionErrors => client.permissionErrors;

  @override
  void close() => client.close();
}

/// A connection to a Paperless-ngx Instance.
final class PaperlessNgxConnection extends InstanceConnection {
  const PaperlessNgxConnection(this.client);

  final PaperlessNgxClient client;

  @override
  Stream<InstanceError> get permissionErrors => client.permissionErrors;

  @override
  void close() => client.close();
}
