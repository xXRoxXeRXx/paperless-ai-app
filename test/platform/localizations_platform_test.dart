import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// BCP-47 language tags derived from `lib/l10n/app_*.arb`.
///
/// When a language has both a gen-l10n base fallback (`app_pt.arb`,
/// `app_zh.arb`) and a more specific regional/script ARB (`app_pt_BR.arb`,
/// `app_zh_Hans.arb`), only the specific tag is exposed to iOS and Android.
Set<String> _arbLanguageTags() {
  final dir = Directory('lib/l10n');
  final pattern = RegExp(r'^app_(.+)\.arb$');
  final raw = <String>{};
  for (final entity in dir.listSync()) {
    if (entity is! File) continue;
    final name = entity.uri.pathSegments.last;
    final match = pattern.firstMatch(name);
    if (match != null) {
      raw.add(match.group(1)!.replaceAll('_', '-'));
    }
  }
  final languagesWithSubtag = {
    for (final tag in raw)
      if (tag.contains('-')) tag.split('-').first,
  };
  return {
    for (final tag in raw)
      if (!languagesWithSubtag.contains(tag)) tag,
  };
}

void main() {
  test('iOS CFBundleLocalizations lists exactly the languages that have an ARB file', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    final block = RegExp(
      r'<key>CFBundleLocalizations</key>\s*<array>(.*?)</array>',
      dotAll: true,
    ).firstMatch(plist);
    expect(
      block,
      isNotNull,
      reason: 'CFBundleLocalizations missing in Info.plist',
    );

    final iosLocales = {
      for (final m in RegExp(
        r'<string>([^<]+)</string>',
      ).allMatches(block!.group(1)!))
        m.group(1)!,
    };

    expect(iosLocales, _arbLanguageTags());
  });

  test('Android locales_config.xml lists exactly the languages that have an ARB file', () {
    final configFile = File('android/app/src/main/res/xml/locales_config.xml');
    expect(
      configFile.existsSync(),
      isTrue,
      reason: 'android/app/src/main/res/xml/locales_config.xml must exist',
    );
    final xml = configFile.readAsStringSync();
    final androidLocales = {
      for (final m in RegExp(r'android:name="([^"]+)"').allMatches(xml))
        m.group(1)!,
    };

    expect(androidLocales, _arbLanguageTags());
  });

  test(
    'AndroidManifest.xml wires android:localeConfig to @xml/locales_config',
    () {
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync()
          .replaceAll(RegExp(r'\s+'), ' ');

      expect(
        manifest,
        matches(
          RegExp(
            r'<application\b[^>]*\bandroid:localeConfig="@xml/locales_config"',
          ),
        ),
      );
    },
  );
}
