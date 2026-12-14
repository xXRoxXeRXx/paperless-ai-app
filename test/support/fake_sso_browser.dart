import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_sso.dart';
import 'package:paperless_ai/core/instance/sso_browser.dart';

/// The system browser of a single sign-on: runs the sign-in with
/// [authorize] (such as `FakeNgxInstance.authorize` or
/// `FakeInstance.authorizeApp`), which returns the one-time code, and
/// comes back to the app, or does what a test asks.
class FakeSsoBrowser implements SsoBrowser {
  FakeSsoBrowser(this.authorize);

  final String Function(Uri url) authorize;

  /// Every page the app opened, in order.
  final List<Uri> opened = [];

  /// The user closes the browser.
  bool cancel = false;

  /// The callback carries this OAuth error, such as `access_denied`.
  String? providerError;

  /// ... and this `error_description`.
  String? providerErrorDescription;

  /// The callback carries this `state` instead of the one sent.
  String? forgedState;

  @override
  Future<Uri> signIn(Uri url) async {
    opened.add(url);
    if (cancel) throw const SsoCancelledError();
    final state = forgedState ?? url.queryParameters['state']!;
    final params = providerError != null
        ? {
            'error': providerError!,
            'error_description': ?providerErrorDescription,
            'state': state,
          }
        : {'code': authorize(url), 'state': state};
    return Uri.parse(ssoRedirectUri).replace(queryParameters: params);
  }
}
