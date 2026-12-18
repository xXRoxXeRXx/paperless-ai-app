import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/app/app.dart';
import 'package:paperless_ai/l10n/generated/app_localizations.dart';

void main() {
  const supported = AppLocalizations.supportedLocales;

  const ptBR = Locale('pt', 'BR');
  const zhHans = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans');

  group('resolveLocale', () {
    test('matches every supported language directly', () {
      for (final locale in const <Locale>[
        Locale('de'),
        Locale('en'),
        Locale('es'),
        Locale('fr'),
        Locale('it'),
        Locale('ja'),
        Locale('nl'),
        Locale('pl'),
        ptBR,
        zhHans,
      ]) {
        expect(resolveLocale([locale], supported), locale);
      }
    });

    test('matches regional variants of single-script languages', () {
      expect(
        resolveLocale([const Locale('de', 'AT')], supported),
        const Locale('de'),
      );
      expect(
        resolveLocale([const Locale('fr', 'CA')], supported),
        const Locale('fr'),
      );
      expect(
        resolveLocale([const Locale('es', 'MX')], supported),
        const Locale('es'),
      );
      expect(
        resolveLocale([const Locale('nl', 'BE')], supported),
        const Locale('nl'),
      );
    });

    test('maps pt and pt-PT to pt_BR', () {
      expect(resolveLocale([const Locale('pt')], supported), ptBR);
      expect(resolveLocale([const Locale('pt', 'PT')], supported), ptBR);
      expect(resolveLocale([const Locale('pt', 'BR')], supported), ptBR);
    });

    test('maps zh, zh-CN, zh-SG and zh-Hans-* to zh_Hans', () {
      expect(resolveLocale([const Locale('zh')], supported), zhHans);
      expect(resolveLocale([const Locale('zh', 'CN')], supported), zhHans);
      expect(resolveLocale([const Locale('zh', 'SG')], supported), zhHans);
      expect(
        resolveLocale([
          const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
        ], supported),
        zhHans,
      );
      expect(
        resolveLocale([
          const Locale.fromSubtags(
            languageCode: 'zh',
            scriptCode: 'Hans',
            countryCode: 'CN',
          ),
        ], supported),
        zhHans,
      );
      expect(
        resolveLocale([
          const Locale.fromSubtags(
            languageCode: 'zh',
            scriptCode: 'Hans',
            countryCode: 'HK',
          ),
        ], supported),
        zhHans,
      );
    });

    test('keeps Traditional Chinese on English when no other preferred language matches', () {
      expect(
        resolveLocale([const Locale('zh', 'TW')], supported),
        const Locale('en'),
      );
      expect(
        resolveLocale([const Locale('zh', 'HK')], supported),
        const Locale('en'),
      );
      expect(
        resolveLocale([const Locale('zh', 'MO')], supported),
        const Locale('en'),
      );
      expect(
        resolveLocale([
          const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
        ], supported),
        const Locale('en'),
      );
      expect(
        resolveLocale([
          const Locale.fromSubtags(
            languageCode: 'zh',
            scriptCode: 'Hant',
            countryCode: 'TW',
          ),
        ], supported),
        const Locale('en'),
      );
    });

    test('falls through from Traditional Chinese to the next supported preferred language', () {
      expect(
        resolveLocale([
          const Locale('zh', 'TW'),
          const Locale('de'),
        ], supported),
        const Locale('de'),
      );
    });

    test('falls back to English for unsupported or empty preferences', () {
      expect(
        resolveLocale([const Locale('ru')], supported),
        const Locale('en'),
      );
      expect(
        resolveLocale([const Locale('sv', 'SE')], supported),
        const Locale('en'),
      );
      expect(resolveLocale(const [], supported), const Locale('en'));
      expect(resolveLocale(null, supported), const Locale('en'));
    });
  });
}
