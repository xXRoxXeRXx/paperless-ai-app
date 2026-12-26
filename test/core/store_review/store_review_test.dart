import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:paperless_ai/core/store_review/store_review.dart';

void _installedBy(String? installer) => PackageInfo.setMockInitialValues(
  appName: 'Paperless-AI',
  packageName: 'io.github.xxroxxerxx.paperless_ai',
  version: '1.0.0',
  buildNumber: '1',
  buildSignature: '',
  installerStore: installer,
);

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test(
    'on Android only an install from Google Play is a store install',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      const review = DeviceStoreReview(appleId: null);

      _installedBy('com.android.vending');
      expect(await review.isStoreInstall(), isTrue);
      expect(await review.hasListing(), isTrue);

      for (final other in [null, 'com.google.android.packageinstaller']) {
        _installedBy(other);
        expect(await review.isStoreInstall(), isFalse);
        expect(await review.hasListing(), isFalse);
      }
    },
  );

  test(
    'iOS is a store install, with a listing once the Apple ID is known',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      _installedBy(null);

      expect(
        await const DeviceStoreReview(appleId: null).isStoreInstall(),
        isTrue,
      );
      expect(
        await const DeviceStoreReview(appleId: null).hasListing(),
        isFalse,
      );
      expect(await const DeviceStoreReview(appleId: '1').hasListing(), isTrue);
    },
  );
}
