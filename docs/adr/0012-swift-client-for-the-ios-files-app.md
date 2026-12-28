# The iOS Files app gets the archive through a small client in Swift

An exception to [ADR 0003](0003-talk-to-paperless-ai-or-paperless-ngx-api.md) for one iOS extension: its server traffic does not run in Dart. It still talks only to the Instance of each Account. Follows [ADR 0010](0010-archive-in-androids-file-picker.md), which opened the archive to other apps on Android.

On iOS, a location in the Files app and in other apps' file pickers needs a File Provider extension (#352). It is a process of its own that the system starts without the app. On Android the provider asks a headless Flutter engine, so that no second client is needed. That does not work here: an Apple engineer names a [memory limit of 20 MB](https://developer.apple.com/forums/thread/739839) for these extensions, and a minimal Share Extension with Flutter takes 60 to 80 MB in a release build (`flutter/flutter#135243`). Without a view it would take less, but hardly below 20 MB. We have not measured it ourselves.

So the extension is written in Swift, with a small HTTP client of its own for both APIs. The app does everything that does not have to happen in the extension: connecting, signing in, detecting the Instance Type and working out the Capabilities. It publishes the result, and the extension only lists, reads and changes Documents.

It uses `NSFileProviderReplicatedExtension`, which iOS has from 16 on. The app itself still runs on iOS 15, without the locations.

We rejected three alternatives. A Flutter engine in the extension does not fit, as above. An extension that only passes on what the app has stored would show the pinned Documents, not the archive, because the app cannot be started to fetch the rest. The older `NSFileProviderExtension` would cover iOS 15, but Apple has replaced it, and the extension would have to manage the local copies itself.

## The client

- It keeps the rules of the Dart clients: no redirects followed, the API Key or API Token only in a header, Proxy Headers under the protocol's own (ADR 0005), the Client Certificate only for its Instance (ADR 0007), the API versions of ADR 0003. It keeps no cookies and no response cache.
- Files go straight to and from disk, never into memory as a whole, and lists are read page by page.
- **Plain HTTP is left out at first.** ADR 0009 requires connecting to the very address that was checked. `URLSession` resolves the name itself, so this needs a connection of its own on Apple's Network framework. Until that exists, an Account with an `http://` URL gets no location, rather than one without the check.
- Its tests use the same recorded answers and the same cases as the Dart clients, so that a change to one that the other lacks is noticed.

## What the app and the extension share

- **Accounts:** they move into a Keychain access group that only the app and this extension have. The App Group would work too, but the Share Extension and the Widget are in it and have no need for credentials. The app copies the record, reads it back, and only then deletes the old one; when that fails, it goes on with the old one and tries again at the next start. `first_unlock_this_device` stays. Only the app writes the record. Leftovers of an earlier install are cleared there too.
- **State:** the app writes a file into the App Group with each Account's id, the location's name, the Capabilities the extension needs, the ids of the pinned Documents and whether the app lock is on. No credentials. The Instance has the last word on what is allowed.
- **Nothing else moves.** The upload queue, the cache and the pinned files stay in the app's container, and the extension never touches them. So `AppLocks` need not hold across the two processes.

## Consequences

- There are now two clients to keep up. A change to either API, to signing requests or to the rules for connecting has to be made in Swift as well.
- **One location per Account** (`NSFileProviderDomain`), added on sign-in and removed with all its copies on sign-out. At every start the app adds missing ones and removes leftover ones, so Accounts from before the update get theirs without signing in again.
- **A Document has one id per folder.** On iOS an item has exactly one parent folder, while a Document appears under All documents, its Library, its tags and more. Its id therefore names the folder too: `all/doc/42`, `tag/7/2/doc/42`. Folders keep the ids of `ArchiveEntryId`. A Document opened from two folders is downloaded twice, and a change in one folder has to be signalled for the others.
- **No search of the whole archive.** `NSFileProviderSearching` exists only on macOS. The Files app finds what the system already knows, such as folders opened before. Searching everything stays in the app.
- **App lock: no location while it is on.** The system keeps names and downloaded files itself and shows them without asking the extension, so refusing requests would not close the archive. Turning the lock on removes the locations and their copies. An unlock in the Files app can replace this once a device shows that it hides both.
- **Changes** made in the app are signalled to the system, and those made in the Files app to the running app. There is no push from the Instance: what others change there shows up when the app signals it, at its start or on a refresh. When the extension cannot say what changed, it lets the system list the folder anew rather than report that nothing did.
- **Saving does not go through the app's upload queue,** unlike on Android. The system keeps a saved file and tries again when the extension reports that the Instance is out of reach. Such a file shows in the Files app as waiting, not in Uploads. Before a location is removed, files still waiting must be dealt with: the user is told, and they are not dropped silently.
- **Pinned Documents** are marked to be kept downloaded (`contentPolicy`), instead of copying the app's files. The system downloads them itself, so right after pinning they may not be available offline yet.
- The extension needs an App ID, a provisioning profile, the App Group and the Keychain group, and always the app's own version number.
- `PRIVACY.md` has to name the copies the system keeps.

## To confirm on a device

These rest on documentation only. If one fails, this ADR is amended before the part that needs it is built.

- Memory use while listing a large folder and while loading and saving a large file.
- The Keychain move on an update from the released version, with several Accounts.
- Whether `SecPKCS12Import` reads every Client Certificate the app accepts. An Account whose certificate it cannot read gets no location.
- That removing a location deletes its copies, and how files still waiting can be found before.
- That pinned Documents are downloaded and stay so.
- Whether `notAuthenticated` with a File Provider UI extension gives an unlock that hides names and files until then.
