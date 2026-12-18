import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'web_link.dart';

/// Opens web links outside the app (device seam), in the browser.
abstract interface class LinkOpener {
  /// Opens [url] in the browser. False when no app could open it, or when
  /// [url] is no web link (see [isWebLink]).
  Future<bool> open(Uri url);
}

/// [LinkOpener] with the platform's browser.
class DeviceLinkOpener implements LinkOpener {
  const DeviceLinkOpener();

  @override
  Future<bool> open(Uri url) async {
    // Never hands another scheme (`intent:`, `file:`, an app's own) to the
    // system, whatever the caller checked.
    if (!isWebLink(url)) return false;
    return launchUrl(url, mode: LaunchMode.externalApplication);
  }
}

/// The app's [LinkOpener]. Override in tests with a fake.
final linkOpenerProvider = Provider<LinkOpener>(
  (ref) => const DeviceLinkOpener(),
);
