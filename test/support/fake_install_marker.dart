import 'package:paperless_ai/core/install/install_marker.dart';

/// In-memory stand-in for the uninstall-cleared launch marker (device seam).
///
/// Defaults to "already launched", so tests that do not care about a fresh
/// install keep their stored credentials.
class FakeInstallMarker implements InstallMarker {
  FakeInstallMarker({this.launched = true});

  /// A marker as found on the first launch after an install.
  FakeInstallMarker.freshInstall() : launched = false;

  bool launched;

  @override
  Future<bool> hasLaunched() async => launched;

  @override
  Future<void> markLaunched() async => launched = true;
}
