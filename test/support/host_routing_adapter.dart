import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Sends each request to the fake Instance for its host, so one app can
/// hold Accounts on several fakes, such as a Paperless-AI and a
/// Paperless-ngx Instance.
class HostRoutingAdapter implements HttpClientAdapter {
  HostRoutingAdapter(this.byHost);

  /// The fake for each host, such as `fake.ngx`.
  final Map<String, HttpClientAdapter> byHost;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    final adapter = byHost[options.uri.host];
    if (adapter == null) {
      throw StateError('No fake Instance for ${options.uri.host}');
    }
    return adapter.fetch(options, requestStream, cancelFuture);
  }

  @override
  void close({bool force = false}) {}
}
