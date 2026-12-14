import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_sso.dart';
import 'package:paperless_ai/core/instance/sso_browser.dart';

import 'fake_ngx_instance.dart';

/// The system browser of a single sign-on: signs [ngx]'s `ssoUser` in at
/// its identity provider and returns to the app, or does what a test asks.
class FakeSsoBrowser implements SsoBrowser {
  FakeSsoBrowser(this.ngx);

  final FakeNgxInstance ngx;

  /// Every page the app opened, in order.
  final List<Uri> opened = [];

  /// The user closes the browser.
  bool cancel = false;

  /// The provider returns this OAuth error, such as `access_denied`.
  String? providerError;

  /// The callback carries this `state` instead of the one sent.
  String? forgedState;

  @override
  Future<Uri> signIn(Uri url) async {
    opened.add(url);
    if (cancel) throw const SsoCancelledError();
    final state = forgedState ?? url.queryParameters['state']!;
    final params = providerError != null
        ? {'error': providerError!, 'state': state}
        : {'code': ngx.authorize(url), 'state': state};
    return Uri.parse(ssoRedirectUri).replace(queryParameters: params);
  }
}
