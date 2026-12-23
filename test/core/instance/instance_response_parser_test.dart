import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_response_parser.dart';

void main() {
  final fixedNow = DateTime.utc(2026, 6, 1, 12, 0, 0);
  DateTime now() => fixedNow;

  group('isSuccessStatus', () {
    test('accepts 2xx and rejects other status codes', () {
      expect(isSuccessStatus(200), isTrue);
      expect(isSuccessStatus(204), isTrue);
      expect(isSuccessStatus(299), isTrue);
      expect(isSuccessStatus(199), isFalse);
      expect(isSuccessStatus(300), isFalse);
      expect(isSuccessStatus(404), isFalse);
      expect(isSuccessStatus(500), isFalse);
    });
  });

  group('parseContentDispositionFileName', () {
    test('prefers RFC 5987 UTF-8 filename* over plain filename', () {
      expect(
        parseContentDispositionFileName(
          "attachment; filename=\"fallback.pdf\"; filename*=UTF-8''Rechnung%20%C3%9Cbersicht.pdf",
        ),
        'Rechnung Übersicht.pdf',
      );
    });

    test('falls back to plain filename when filename* is malformed', () {
      expect(
        parseContentDispositionFileName(
          "attachment; filename=\"fallback.pdf\"; filename*=UTF-8''bad%ZZname.pdf",
        ),
        'fallback.pdf',
      );
    });

    test('parses quoted and bare filename parameters', () {
      expect(
        parseContentDispositionFileName('attachment; filename="archive.zip"'),
        'archive.zip',
      );
      expect(
        parseContentDispositionFileName(
          'attachment; filename=report.pdf; size=10',
        ),
        'report.pdf',
      );
    });

    test('returns null when header is missing or has no filename', () {
      expect(parseContentDispositionFileName(null), isNull);
      expect(parseContentDispositionFileName(''), isNull);
      expect(parseContentDispositionFileName('inline'), isNull);
    });
  });

  group('parseRetryAfter', () {
    test('parses delta seconds and clamps non-positive values to 1s', () {
      expect(parseRetryAfter('45', now: now), const Duration(seconds: 45));
      expect(parseRetryAfter(' 12 ', now: now), const Duration(seconds: 12));
      expect(parseRetryAfter('0', now: now), const Duration(seconds: 1));
      expect(parseRetryAfter('-5', now: now), const Duration(seconds: 1));
    });

    test('parses HTTP-date relative to now and clamps past dates to 1s', () {
      final future = HttpDate.format(fixedNow.add(const Duration(seconds: 30)));
      final past = HttpDate.format(
        fixedNow.subtract(const Duration(seconds: 10)),
      );
      expect(parseRetryAfter(future, now: now), const Duration(seconds: 30));
      expect(parseRetryAfter(past, now: now), const Duration(seconds: 1));
    });

    test('returns null for null or unparseable headers', () {
      expect(parseRetryAfter(null, now: now), isNull);
      expect(parseRetryAfter('not-a-date', now: now), isNull);
    });
  });

  group('parseJsonBody', () {
    test('decodes valid JSON when content type indicates JSON', () {
      expect(parseJsonBody('application/json; charset=utf-8', '{"ok":true}'), {
        'ok': true,
      });
    });

    test('returns null for non-JSON, empty, or malformed bodies', () {
      expect(parseJsonBody('text/plain', '{"ok":true}'), isNull);
      expect(parseJsonBody('application/json', ''), isNull);
      expect(parseJsonBody('application/json', null), isNull);
      expect(parseJsonBody('application/json', '{broken'), isNull);
    });
  });

  group('parseMissingScope', () {
    test('extracts known ApiKeyScope from error message', () {
      expect(
        parseMissingScope({'error': 'Key requires the "write" scope'}),
        ApiKeyScope.write,
      );
    });

    test('returns null for unknown scope or missing error message', () {
      expect(
        parseMissingScope({'error': 'Key requires the "unknown" scope'}),
        isNull,
      );
      expect(parseMissingScope({'error': 123}), isNull);
      expect(parseMissingScope(null), isNull);
    });
  });

  group('mapHttpError', () {
    test('maps status codes and payloads to matching InstanceError', () {
      expect(
        mapHttpError(status: 302, json: null, retryAfter: null, now: now),
        isA<NotPaperlessAiError>(),
      );
      expect(
        mapHttpError(status: 503, json: null, retryAfter: null, now: now),
        isA<InternalError>().having((e) => e.statusCode, 'statusCode', 503),
      );
      expect(
        mapHttpError(
          status: 401,
          json: {'code': 'invalid_key'},
          retryAfter: null,
          now: now,
        ),
        isA<UnauthorizedError>().having((e) => e.code, 'code', 'invalid_key'),
      );
      expect(
        mapHttpError(
          status: 403,
          json: {'code': 'scope_missing', 'error': 'Needs the "read" scope'},
          retryAfter: null,
          now: now,
        ),
        isA<MissingScopeError>().having(
          (e) => e.scope,
          'scope',
          ApiKeyScope.read,
        ),
      );
      expect(
        mapHttpError(
          status: 403,
          json: {'code': 'forbidden'},
          retryAfter: null,
          now: now,
        ),
        isA<ForbiddenError>().having((e) => e.code, 'code', 'forbidden'),
      );
      expect(
        mapHttpError(status: 404, json: null, retryAfter: null, now: now),
        isA<NotFoundError>(),
      );
      expect(
        mapHttpError(status: 409, json: null, retryAfter: null, now: now),
        isA<ConflictError>(),
      );
      expect(
        mapHttpError(status: 429, json: null, retryAfter: '15', now: now),
        isA<RateLimitedError>().having(
          (e) => e.retryAfter,
          'retryAfter',
          const Duration(seconds: 15),
        ),
      );
      expect(
        mapHttpError(
          status: 422,
          json: {'code': 'invalid_input'},
          retryAfter: null,
          now: now,
        ),
        isA<BadRequestError>()
            .having((e) => e.statusCode, 'statusCode', 422)
            .having((e) => e.code, 'code', 'invalid_input'),
      );
    });

    test('keeps what Paperless-AI said for a 400, for matching only', () {
      expect(
        mapHttpError(
          status: 400,
          json: {'error': 'No library “Family”'},
          retryAfter: null,
          now: now,
        ),
        isA<BadRequestError>().having(
          (e) => e.message,
          'message',
          'No library “Family”',
        ),
      );
      expect(
        mapHttpError(status: 400, json: null, retryAfter: null, now: now),
        isA<BadRequestError>().having((e) => e.message, 'message', isNull),
      );
    });
  });

  group('mapDioException', () {
    final options = RequestOptions(path: '/api/health');

    test('maps TLS/certificate failures to CertificateError', () {
      expect(
        mapDioException(
          DioException(
            requestOptions: options,
            error: const HandshakeException('bad cert'),
          ),
        ),
        isA<CertificateError>(),
      );
      expect(
        mapDioException(
          DioException(
            requestOptions: options,
            type: DioExceptionType.badCertificate,
          ),
        ),
        isA<CertificateError>(),
      );
    });

    test(
      'maps timeouts to TimeoutError and other failures to UnreachableError',
      () {
        for (final type in [
          DioExceptionType.connectionTimeout,
          DioExceptionType.sendTimeout,
          DioExceptionType.receiveTimeout,
        ]) {
          expect(
            mapDioException(DioException(requestOptions: options, type: type)),
            isA<TimeoutError>(),
          );
        }
        expect(
          mapDioException(
            DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
            ),
          ),
          isA<UnreachableError>(),
        );
      },
    );

    test('tells whether the Instance may have received the request', () {
      bool sent(DioExceptionType type, [Object? error]) =>
          switch (mapDioException(
            DioException(requestOptions: options, type: type, error: error),
          )) {
            TimeoutError(:final requestSent) ||
            UnreachableError(:final requestSent) => requestSent,
            final other => fail('$other'),
          };

      expect(sent(DioExceptionType.connectionTimeout), isFalse);
      expect(
        sent(
          DioExceptionType.connectionError,
          const SocketException('Failed host lookup'),
        ),
        isFalse,
      );
      expect(sent(DioExceptionType.sendTimeout), isTrue);
      expect(sent(DioExceptionType.receiveTimeout), isTrue);
      expect(
        sent(
          DioExceptionType.connectionError,
          const HttpException(
            'Connection closed before full header was received',
          ),
        ),
        isTrue,
      );
      // The connection broke while waiting for the answer.
      expect(
        sent(
          DioExceptionType.unknown,
          const SocketException('Connection reset by peer'),
        ),
        isTrue,
      );
    });
  });

  group('a server asking for a client certificate', () {
    final options = RequestOptions(path: '/api/session');

    // What Dart's TLS reported against Go's TLS server (Caddy, Traefik)
    // with client authentication required.
    const alerts = {
      'TLS 1.3, no certificate': HttpException(
        'TLSV1_ALERT_CERTIFICATE_REQUIRED(../../third_party/boringssl/src/'
        'ssl/tls_record.cc:491) error 268436572',
      ),
      'TLS 1.3, untrusted certificate': HttpException(
        'TLSV1_ALERT_UNKNOWN_CA(../../third_party/boringssl/src/ssl/'
        'tls_record.cc:491) error 268436504',
      ),
      'TLS 1.2, no certificate': HandshakeException(
        'Handshake error in client',
        OSError(
          'SSLV3_ALERT_HANDSHAKE_FAILURE(../../third_party/boringssl/src/'
          'ssl/tls_record.cc:491)',
        ),
      ),
      'TLS 1.2, untrusted certificate': HandshakeException(
        'Handshake error in client',
        OSError('TLSV1_ALERT_UNKNOWN_CA(tls_record.cc:491)'),
      ),
    };

    alerts.forEach((name, error) {
      test('maps the alert to ClientCertificateRequiredError: $name', () {
        expect(
          mapDioException(DioException(requestOptions: options, error: error)),
          isA<ClientCertificateRequiredError>(),
        );
      });
    });

    test('an untrusted server certificate stays a CertificateError', () {
      expect(
        mapDioException(
          DioException(
            requestOptions: options,
            error: const HandshakeException(
              'Handshake error in client',
              OSError('CERTIFICATE_VERIFY_FAILED: unable to get local issuer'),
            ),
          ),
        ),
        isA<CertificateError>(),
      );
    });

    test('nginx refusing a request without a certificate is recognised', () {
      expect(
        isClientCertificateRefusal(
          400,
          '<center>No required SSL certificate was sent</center>',
        ),
        isTrue,
      );
      expect(
        isClientCertificateRefusal(
          400,
          '<center>The SSL certificate error</center>',
        ),
        isTrue,
      );
      expect(isClientCertificateRefusal(400, '<h1>Bad Request</h1>'), isFalse);
      expect(
        isClientCertificateRefusal(403, 'No required SSL certificate was sent'),
        isFalse,
      );
    });
  });

  group('error body decoding', () {
    test(
      'decodeErrorBytes caps oversized payloads at maxInstanceErrorBodyBytes',
      () {
        final oversized = Uint8List.fromList(
          List<int>.filled(maxInstanceErrorBodyBytes + 100, 0x61),
        );
        final decoded = decodeErrorBytes(oversized);
        expect(decoded.length, maxInstanceErrorBodyBytes);
      },
    );

    test(
      'readErrorText reads stream up to cap and returns null for null body',
      () async {
        expect(await readErrorText(null), isNull);

        final chunks = [
          Uint8List.fromList(utf8.encode('hello ')),
          Uint8List.fromList(utf8.encode('world')),
        ];
        final body = ResponseBody(Stream.fromIterable(chunks), 400);
        expect(await readErrorText(body), 'hello world');

        final hugeChunk = Uint8List.fromList(
          List<int>.filled(maxInstanceErrorBodyBytes + 50, 0x78),
        );
        final capped = ResponseBody(Stream.value(hugeChunk), 500);
        expect(
          (await readErrorText(capped))!.length,
          maxInstanceErrorBodyBytes,
        );
      },
    );
  });
}
