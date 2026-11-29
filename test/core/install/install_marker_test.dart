import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/install/install_marker.dart';

import '../../support/fake_preference_store.dart';

void main() {
  test(
    'reports not launched on a fresh install and launched after marking',
    () async {
      final preferences = FakePreferenceStore.freshInstall();
      final marker = InstallMarker(preferences);

      expect(await marker.hasLaunched(), isFalse);

      await marker.markLaunched();

      expect(await marker.hasLaunched(), isTrue);
      expect(await preferences.getBool(InstallMarker.key), isTrue);
    },
  );
}
