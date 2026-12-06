import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Answers every request with 429 and the given `Retry-After` header.
class RetryAfterAdapter implements HttpClientAdapter {
  RetryAfterAdapter(this.retryAfter);

  final String retryAfter;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    '{}',
    429,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
      'retry-after': [retryAfter],
    },
  );

  @override
  void close({bool force = false}) {}
}
