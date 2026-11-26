import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Lists the licences of the fonts and the logo bundled in `assets/` on the
/// app's licence page, next to the licences of the packages. Call once at
/// startup.
void registerBundledLicences() {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(
      const ['Geist', 'Geist Mono'],
      await rootBundle.loadString('assets/fonts/OFL.txt'),
    );
    yield LicenseEntryWithLineBreaks(
      const ['Paperless-AI logo'],
      await rootBundle.loadString('assets/brand/LICENSE'),
    );
  });
}
