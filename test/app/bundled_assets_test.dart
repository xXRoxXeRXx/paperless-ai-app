import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/app/bundled_licences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Roboto, Roboto Mono and the logo ship inside the app, '
      'so they work offline and look the same on every device', () async {
    for (final asset in [
      'assets/fonts/Roboto-Regular.ttf',
      'assets/fonts/Roboto-Medium.ttf',
      'assets/fonts/RobotoMono-Regular.ttf',
      'assets/brand/logo.png',
    ]) {
      final bytes = await rootBundle.load(asset);
      expect(bytes.lengthInBytes, greaterThan(0), reason: asset);
    }
  });

  test('the licences of the bundled fonts are listed', () async {
    registerBundledLicences();

    final entries = await LicenseRegistry.licenses.toList();
    final packages = {for (final e in entries) ...e.packages};
    expect(packages, containsAll(['Roboto', 'Roboto Mono']));
    // The logo is the app's own, no longer the one of Paperless-AI.
    expect(packages, isNot(contains('Paperless-AI logo')));
    final roboto = entries.firstWhere((e) => e.packages.contains('Roboto'));
    expect(
      roboto.paragraphs.map((p) => p.text).join('\n'),
      contains('SIL Open Font License'),
    );
  });
}
