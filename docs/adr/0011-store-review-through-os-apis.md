# Store review through OS APIs

A deliberate exception to [ADR 0003](0003-talk-to-paperless-ai-or-paperless-ngx-api.md), which stays unchanged: the review prompt and the store listing go through the OS or the store, not through `lib/core/instance/` (#274). The app itself sends nothing to Google or Apple, and nothing about the Instance, the Account or the Documents takes part.

The app uses `in_app_review` (MIT), which wraps the Google Play In-App Review API and StoreKit. We rejected `rate_my_app`: its own dialogs do not fit [ADR 0002](0002-native-material-3.md), and asking "Do you like the app?" first filters reviews, which the store guidelines discourage. `app_review` and `launch_review` are older and only open the store page.

The app asks right after the Instance accepted a file the user chose, and only when all of these hold: 5 such uploads, 7 days with the app in the foreground, an install from a store, no request yet for this version, none in the last 90 days, and no failed upload or sign-in since the app was started. Files from Watched Folders do not count.

Whether the app came from a store is checked at runtime: the installer is `com.android.vending` on Android; iOS always counts. One build serves both Google Play and GitHub Releases, and Google Play shows no prompt for a sideloaded APK. **Rate the app** in the settings therefore opens the store listing for a store install and the GitHub repository otherwise.

## Consequences

- The APK on GitHub Releases contains Google's proprietary `com.google.android.play:review`. F-Droid would refuse it and IzzyOnDroid would flag it. A build flavor without Google libraries is out of scope until one of them is planned.
- The OS may show nothing and never tells the app. No flow depends on the prompt, and the time and version of a request are stored before it is made.
- The counters stay on the device in shared preferences, for all Accounts together, and survive a sign-out.
- A manual upload that the background run of Watched Folders sent while the app was closed is not counted.
- Opening the listing on iOS needs the app's Apple ID (`appStoreId` in `lib/core/store_review/store_review.dart`). It is null until the app is in the App Store; until then the row opens the GitHub repository there.
