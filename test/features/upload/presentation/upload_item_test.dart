import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/features/upload/presentation/upload_item.dart';

void main() {
  group('answerMayBeLost', () {
    test('without an answer', () {
      expect(answerMayBeLost(const UnreachableError()), isTrue);
      expect(answerMayBeLost(const TimeoutError()), isTrue);
    });

    test('not after an answer', () {
      for (final error in const <InstanceError>[
        BadRequestError(statusCode: 400),
        UnauthorizedError(),
        ForbiddenError(),
        NotFoundError(),
        ConflictError(),
        BadRequestError(statusCode: 413),
        RateLimitedError(),
        InternalError(statusCode: 504),
      ]) {
        expect(answerMayBeLost(error), isFalse, reason: '$error');
      }
    });
  });
}
