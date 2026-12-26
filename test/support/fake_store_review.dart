import 'package:paperless_ai/core/store_review/store_review.dart';

/// Stands in for the store the app came from (device seam). By default the
/// app was installed by hand from an APK.
class FakeStoreReview implements StoreReview {
  FakeStoreReview({this.storeInstall = false, bool? listing})
    : listing = listing ?? storeInstall;

  bool storeInstall;
  bool listing;

  /// Runs when a review is requested.
  void Function()? onRequest;

  int requests = 0;
  int listingsOpened = 0;

  @override
  Future<bool> isStoreInstall() async => storeInstall;

  @override
  Future<bool> hasListing() async => listing;

  @override
  Future<void> requestReview() async {
    requests++;
    onRequest?.call();
  }

  @override
  Future<void> openListing() async => listingsOpened++;
}
