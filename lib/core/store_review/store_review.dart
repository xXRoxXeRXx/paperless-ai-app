import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// The app's numeric Apple ID in the App Store, which its listing is opened
/// with. Null until the app is released there: iOS then offers the GitHub
/// repository instead.
const String? appStoreId = null;

/// Reviews in the store the app was installed from (device seam). Goes
/// through the OS, never through the Instance (ADR 0011).
abstract interface class StoreReview {
  /// Whether the app was installed from Google Play, or runs on iOS. False
  /// for an APK installed by hand, which cannot be reviewed.
  Future<bool> isStoreInstall();

  /// Whether [openListing] has a listing to open.
  Future<bool> hasListing();

  /// Asks the OS for its review prompt. It may show nothing, and never
  /// tells whether it did.
  Future<void> requestReview();

  /// Opens the app's listing in the store.
  Future<void> openListing();
}

/// [StoreReview] with the Google Play In-App Review API and StoreKit.
class DeviceStoreReview implements StoreReview {
  const DeviceStoreReview({this.appleId = appStoreId});

  /// The installer Android names for an app from Google Play.
  static const googlePlayInstaller = 'com.android.vending';

  /// See [appStoreId].
  final String? appleId;

  @override
  Future<bool> isStoreInstall() async => switch (defaultTargetPlatform) {
    TargetPlatform.iOS => true,
    TargetPlatform.android =>
      (await PackageInfo.fromPlatform()).installerStore == googlePlayInstaller,
    _ => false,
  };

  @override
  Future<bool> hasListing() async =>
      await isStoreInstall() &&
      (defaultTargetPlatform != TargetPlatform.iOS || appleId != null);

  @override
  Future<void> requestReview() async {
    final review = InAppReview.instance;
    if (await review.isAvailable()) await review.requestReview();
  }

  @override
  Future<void> openListing() =>
      InAppReview.instance.openStoreListing(appStoreId: appleId);
}

/// The app's [StoreReview]. Override in tests with a fake.
final storeReviewProvider = Provider<StoreReview>(
  (ref) => const DeviceStoreReview(),
);

/// Whether "Rate the app" opens the store listing; it opens the GitHub
/// repository otherwise.
final hasStoreListingProvider = FutureProvider<bool>(
  (ref) => ref.watch(storeReviewProvider).hasListing(),
);
