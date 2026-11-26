import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/app/bundled_licences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Geist, Geist Mono and the Paperless-AI logo ship inside the app, '
      'so they work offline', () async {
    for (final asset in [
      'assets/fonts/Geist-Regular.ttf',
      'assets/fonts/Geist-SemiBold.ttf',
      'assets/fonts/GeistMono-Regular.ttf',
      'assets/brand/logo.png',
    ]) {
      final bytes = await rootBundle.load(asset);
      expect(bytes.lengthInBytes, greaterThan(0), reason: asset);
    }
  });

  test('the licences of the bundled fonts and logo are listed', () async {
    registerBundledLicences();

    final entries = await LicenseRegistry.licenses.toList();
    final packages = {for (final e in entries) ...e.packages};
    expect(packages, containsAll(['Geist', 'Paperless-AI logo']));
    final geist = entries.firstWhere((e) => e.packages.contains('Geist'));
    expect(
      geist.paragraphs.map((p) => p.text).join('\n'),
      contains('SIL Open Font License'),
    );
  });
}
