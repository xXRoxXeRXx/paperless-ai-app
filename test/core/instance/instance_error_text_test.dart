import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_error_text.dart';
import 'package:paperless_ai/l10n/generated/app_localizations_de.dart';
import 'package:paperless_ai/l10n/generated/app_localizations_en.dart';

void main() {
  final en = AppLocalizationsEn();
  final de = AppLocalizationsDe();

  group('instanceErrorText for 5xx responses', () {
    for (final status in [502, 503, 504]) {
      test(
        'reports HTTP $status as temporarily unavailable in English and German',
        () {
          final error = InternalError(statusCode: status);

          expect(
            instanceErrorText(en, error),
            'The Instance or its connected archive is temporarily unavailable '
            '($status). Try again later.',
          );
          expect(
            instanceErrorText(de, error),
            'Die Instanz oder das angebundene Archiv ist vorübergehend nicht '
            'erreichbar ($status). Versuche es später erneut.',
          );
        },
      );
    }

    test('keeps HTTP 500 as an internal error in English and German', () {
      const error = InternalError(statusCode: 500);

      expect(
        instanceErrorText(en, error),
        'The Instance reported an internal error (500). Try again later.',
      );
      expect(
        instanceErrorText(de, error),
        'Die Instanz hat einen internen Fehler gemeldet (500). Versuche es '
        'später erneut.',
      );
    });
  });

  test('names the Paperless-ngx version the app needs, in English and '
      'German', () {
    const error = UnsupportedPaperlessNgxVersionError(minimum: '2.16.0');

    expect(
      instanceErrorText(en, error),
      'This Instance runs a Paperless-ngx version that is too old. The app '
      'needs Paperless-ngx 2.16.0 or newer.',
    );
    expect(
      instanceErrorText(de, error),
      'Diese Instanz läuft mit einer zu alten Paperless-ngx-Version. Die App '
      'benötigt Paperless-ngx 2.16.0 oder neuer.',
    );
  });
}
