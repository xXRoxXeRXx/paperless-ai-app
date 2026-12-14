import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import 'instance_error.dart';
import 'paperless_ngx_sso.dart';

/// Opens a sign-in page in the system browser and waits for the browser
/// to return to [ssoRedirectUri]. Never a WebView (ADR 0006).
abstract interface class SsoBrowser {
  /// Opens [url] and returns the URL the browser came back with. Throws
  /// [SsoCancelledError] when the user closed the browser.
  Future<Uri> signIn(Uri url);
}

/// [SsoBrowser] on Custom Tabs (Android) and ASWebAuthenticationSession
/// (iOS), through `flutter_web_auth_2`.
class SystemSsoBrowser implements SsoBrowser {
  const SystemSsoBrowser();

  @override
  Future<Uri> signIn(Uri url) async {
    final String result;
    try {
      result = await FlutterWebAuth2.authenticate(
        url: url.toString(),
        callbackUrlScheme: ssoCallbackScheme,
        // An ephemeral session would make the user sign in at the
        // provider every time; the provider's own session is wanted.
        options: const FlutterWebAuth2Options(preferEphemeral: false),
      );
    } on PlatformException catch (e) {
      if (e.code == 'CANCELED' || e.code == 'CANCELLED') {
        throw const SsoCancelledError();
      }
      throw SsoProviderError(code: 'browser_${e.code.toLowerCase()}');
    }
    return Uri.parse(result);
  }
}

/// The browser single sign-on runs in. Tests override it with a fake.
final ssoBrowserProvider = Provider<SsoBrowser>(
  (ref) => const SystemSsoBrowser(),
);
