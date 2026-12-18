import 'dart:ui';

/// Picks the first device language the app supports; English otherwise.
///
/// Portuguese variants (such as `pt-PT`) resolve to `pt_BR`. Simplified
/// Chinese (`zh`, `zh-CN`, `zh-SG`, `zh-Hans-*`) resolves to `zh_Hans`, while
/// Traditional Chinese (`zh-TW`, `zh-HK`, `zh-MO`, `zh-Hant-*`) does not match
/// `zh_Hans` and falls through to the next preferred language or English.
Locale resolveLocale(List<Locale>? preferred, Iterable<Locale> supported) {
  for (final locale in preferred ?? const <Locale>[]) {
    if (locale.languageCode == 'zh') {
      final script =
          locale.scriptCode ??
          (const {'TW', 'HK', 'MO'}.contains(locale.countryCode)
              ? 'Hant'
              : 'Hans');
      for (final candidate in supported) {
        if (candidate.languageCode == 'zh' && candidate.scriptCode == script) {
          return candidate;
        }
      }
      continue;
    }
    if (locale.languageCode == 'pt') {
      for (final candidate in supported) {
        if (candidate.languageCode == 'pt' && candidate.countryCode == 'BR') {
          return candidate;
        }
      }
    }
    for (final candidate in supported) {
      if (candidate.languageCode == locale.languageCode &&
          candidate.countryCode == locale.countryCode) {
        return candidate;
      }
    }
    for (final candidate in supported) {
      if (candidate.languageCode == locale.languageCode) return candidate;
    }
  }
  return const Locale('en');
}
