# iOS Share Extension: setup left for a Mac

The app appears in the iOS share sheet only through a Share Extension target. Adding that target means editing `ios/Runner.xcodeproj/project.pbxproj`, which is done once in Xcode on a Mac and then committed. Everything that is a plain file is already in the repo:

| File | Purpose |
|---|---|
| `ios/ShareExtension/ShareViewController.swift` | Subclass of the plugin's `RSIShareViewController`; loads each shared item as a file of a type the app uploads (the plugin would read text files such as CSV as a string), hands the files over and opens the app at once |
| `ios/ShareExtension/Info.plist` | Share-services extension, offered only when every item is a file of a type the app uploads, up to 20; plain text, HTML and RTF only as a file |
| `ios/ShareExtension/Base.lproj/MainInterface.storyboard` | Storyboard whose controller class is `ShareViewController` |
| `ios/ShareExtension/ShareExtension.entitlements` | App Group `group.io.github.xxroxxerxx.paperlessAi` |
| `ios/Runner/Runner.entitlements` | The same App Group for the app |
| `ios/Runner/Info.plist` | `ShareMedia-$(PRODUCT_BUNDLE_IDENTIFIER)` URL scheme and `NSPhotoLibraryUsageDescription` |

No `AppGroupId` key and no `CUSTOM_GROUP_ID` build setting are needed: the plugin defaults to `group.<app bundle id>`, which is the group above. Do not add an `AppGroupId` key without defining `CUSTOM_GROUP_ID`, or it expands to an empty group name and shares never arrive.

## Steps in Xcode

1. `flutter pub get`, then open `ios/Runner.xcworkspace`.
2. **File > New > Target… > iOS > Share Extension.** Product Name `ShareExtension`, language Swift, Embed in Application `Runner`. Bundle identifier must come out as `io.github.xxroxxerxx.paperlessAi.ShareExtension` (the plugin derives the app's id by dropping the last component). Choose **Don't Activate** for the scheme prompt.
3. Xcode overwrote the committed files with its template. Restore them: `git checkout -- ios/ShareExtension`. The file references Xcode created (`ShareViewController.swift`, `MainInterface.storyboard`, `Info.plist`) now point at the committed versions.
4. **ShareExtension target > General:**
   - Minimum Deployments: iOS **15.0** (same as Runner).
   - Frameworks and Libraries: **+** > `receive-sharing-intent` (from the `FlutterGeneratedPluginSwiftPackage` / `receive_sharing_intent` package).
5. **ShareExtension target > Build Settings:**
   - `INFOPLIST_FILE` = `ShareExtension/Info.plist`; set `GENERATE_INFOPLIST_FILE` = No if Xcode set it to Yes.
   - `CODE_SIGN_ENTITLEMENTS` = `ShareExtension/ShareExtension.entitlements`.
   - In all three configurations (Debug, Release, Profile): base the target on the Flutter xcconfigs like Runner does (Project > Info > Configurations: Debug → `Flutter/Debug.xcconfig`, Release and Profile → `Flutter/Release.xcconfig`), so `FLUTTER_BUILD_NAME` and `FLUTTER_BUILD_NUMBER` resolve.
6. **Runner target > Build Settings:** `CODE_SIGN_ENTITLEMENTS` = `Runner/Runner.entitlements` in Debug, Release and Profile. (Or add the App Groups capability in Signing & Capabilities and pick `Runner/Runner.entitlements` if Xcode asks; check that it did not create a second entitlements file.)
7. **Signing & Capabilities**, both targets: same Team; App Groups shows `group.io.github.xxroxxerxx.paperlessAi` ticked. With automatic signing Xcode registers the group and both App IDs. With manual signing, register the App Group and both App IDs (App Groups capability) in the Apple Developer portal and create a provisioning profile for each.
8. **Runner target > Build Phases:** drag **Embed Foundation Extensions** (contains `ShareExtension.appex`) **above "Thin Binary"**. Otherwise the build fails with a cycle or "No such module 'receive_sharing_intent'".
9. Leave `Runner/SceneDelegate.swift` as it is; the plugin hooks into `FlutterSceneDelegate` itself.
10. Build and run on a device, then commit `project.pbxproj` and anything Xcode added under `ios/`.

## Check on a device

- Files app: share one PDF, then select a PDF and two images and share them together. The sheet lists Paperless-AI; the app opens on the upload form with all files.
- Photos: share two photos. Same result.
- Share a PDF while the app is closed (cold start) and while it is open on another screen.
- Mail: share a `.docx` and an `.eml` attachment. Files: share a CSV, a TXT and an `.xlsx`. The app opens and uploads each with its name and extension.
- Photos: the photo arrives as `.jpg`, not `.heic`.
- Share a text or a link, a text selection, and a page from Safari: Paperless-AI is not offered.
- Share before connecting to an Instance: the files wait and open in the upload form after connecting.
- After the uploads, download the app's containers (Xcode > Devices and Simulators; on a simulator `xcrun simctl get_app_container booted io.github.xxroxxerxx.paperlessAi groups`): the App Group container holds none of the shared files. Share a file while the app is locked, unlock: it still uploads. The Widget still shows its buttons.

## Open point

`NSPhotoLibraryUsageDescription` is English only. A German text needs an `InfoPlist.strings` variant group (de), which also goes through Xcode.
