# iOS Files app extension: signing and checks left for a Mac

The File Provider extension offers the archive in the Files app ([ADR 0012](adr/0012-swift-client-for-the-ios-files-app.md)). Its target `FileProviderExtension` is already in `project.pbxproj`, and CI builds it without signing and tests its core (`ios/ArchiveCore`). Signing and everything the system does need a Mac and a device with iOS 16 or later.

## Signing

1. `flutter pub get`, then open `ios/Runner.xcworkspace`.
2. **Signing & Capabilities** of the targets Runner and FileProviderExtension: the same Team.
   - **App Groups:** `group.io.github.xxroxxerxx.paperlessAi` is ticked in both.
   - **Keychain Sharing:** Runner has `io.github.xxroxxerxx.paperlessAi` first and `io.github.xxroxxerxx.paperlessAi.files` second, the extension only the latter. Do not change the order: new Keychain items of the app go into the first group, and the Accounts are there.
3. With automatic signing, Xcode registers the App ID `io.github.xxroxxerxx.paperlessAi.FileProviderExtension`. With manual signing, register it with the App Groups capability in the Apple Developer portal and create a provisioning profile. Keychain groups need no registration.
4. The extension must have the same version and build number as the app. It takes both from Flutter.

If no location appears, look at the app's own log first (*Could not update the locations in the Files app*), then at the process `FileProviderExtension` in Console.app. A Keychain error `-34018` means that the Keychain group is missing from the signature.

## Check on a device

What ADR 0012 lists under *To confirm*, first of all:

- **Update:** install the released version, sign in to two Accounts, then install this one over it. Both are still signed in, and both have a location after the first start.
- **Memory:** watch the extension in Xcode (Debug > Attach to Process) while it lists a folder with several thousand Documents and while it opens and saves a file of over 100 MB. It must stay well below 20 MB.
- **Client Certificate:** an Account with one can be browsed. An Account whose certificate iOS cannot read has no location.
- **Sign-out:** the location and its files are gone. With flight mode on, save a file first: the confirmation counts it.
- **App lock:** turning it on removes the locations, and turning it off brings them back.
- **Pinned Documents** open in flight mode, some time after they were pinned.

Then, on Paperless-AI and on Paperless-ngx:

- Every folder opens, also one with more than 100 Documents, and thumbnails appear.
- Folders can be filled at all. If they stay empty, check the capabilities in `FileProviderItem`.
- A PDF opens in Quick Look, and one is attached to an e-mail from Mail's file picker.
- A file saved into All documents, a Library and a tag arrives once on the Instance.
- Mark up a PDF: it gets a new version. Change its file on the web in between: the change becomes a new Document.
- Rename and delete a Document. The app shows both when you go back to it, and the other folders in the Files app follow.
- Two Documents with the same title are both there, one with its id in the name. Neither title changes on the Instance.
- Rename a Document on the web, open the app: the Files app shows the new name.
- Flight mode: a folder opened before still lists its Documents. A file saved then is sent once the device is online.
- Revoke the API Key: the Files app asks to sign in. After signing in again in the app, it works again.
- No location on iOS 15 and for an `http://` Account.
