# iOS Widget extension

The Widget (see [GLOSSARY.md](../GLOSSARY.md)) is a WidgetKit extension target, `QuickActionsWidget`, embedded in the app next to the Share Extension. Its target is already in `ios/Runner.xcodeproj/project.pbxproj`; the project was edited without Xcode, so open it once on a Mac and check the points below before the first release with it.

| File | Purpose |
| --- | --- |
| `ios/QuickActionsWidget/QuickActionsWidget.swift` | The widget: small (Scan paper), medium (every button), `accessoryCircular` on iOS 16+ (Scan paper). Reads the buttons the app wrote to the App Group; native texts for the widget gallery in `WidgetStrings` |
| `ios/QuickActionsWidget/Info.plist` | `com.apple.widgetkit-extension` |
| `ios/QuickActionsWidget/QuickActionsWidget.entitlements` | App Group `group.io.github.xxroxxerxx.paperlessAi` |
| `ios/Runner/HomeWidgetLaunch.swift` | Runner side: writes the content to the App Group, reloads the timelines, and passes the Widget's links to Dart (`FlutterSceneLifeCycleDelegate`, registered in `AppDelegate` before the plugins) |
| `ios/Runner/Info.plist` | URL scheme `io.github.xxroxxerxx.paperlessai.widget`; `FlutterDeepLinkingEnabled` off, so no link becomes a route |

The app's minimum stays iOS 15; the Lock Screen widget is offered from iOS 16 on.

## Check in Xcode

1. Open `ios/Runner.xcworkspace`. The target list shows `QuickActionsWidget`; **Runner > Build Phases > Embed Foundation Extensions** holds `ShareExtension.appex` and `QuickActionsWidget.appex`, above "Thin Binary".
2. **QuickActionsWidget target > Signing & Capabilities:** same Team as Runner; App Groups shows `group.io.github.xxroxxerxx.paperlessAi` ticked. With manual signing, register the App ID `io.github.xxroxxerxx.paperlessAi.QuickActionsWidget` with the App Groups capability and create a provisioning profile for it.
3. Build and run on a device. If Xcode rewrites `project.pbxproj` (it may sort or add entries), commit that.

## Check on a device

- Home screen: add the small and the medium widget, in light and dark mode. Signed out each shows "Open app"; after connecting they show the buttons in the app's language.
- Each button opens its workflow: Scan paper the scanner, Upload file the file picker, Search Documents the search field, Archive Chat the chat. Try it with the app closed (cold start) and in the background.
- App lock on: a tap shows the lock first, the workflow opens only after unlocking; cancelling leaves the app where it was.
- An Account without upload: Scan paper and Upload file disappear; switching Account or signing out updates the widget.
- Lock Screen (iOS 16+): add the circular widget; it opens the scanner (or the app when signed out).
- Safari: open `io.github.xxroxxerxx.paperlessai.widget://open/scanPaper?x=1`. The app opens on its last screen and does nothing else.
