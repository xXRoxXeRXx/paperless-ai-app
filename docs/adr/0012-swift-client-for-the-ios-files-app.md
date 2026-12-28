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
- Its core is a Swift package of its own (`ios/ArchiveCore`), so that CI tests it on a Mac without a simulator. The extension compiles the same files. Tables that both clients have, such as the rules of Saved Views and the file types, are compared by a test in Dart.

## What the app and the extension share

- **Accounts:** the app publishes a copy of each Account that has a location into a Keychain access group that only the app and this extension have, one item per Account. The App Group would work too, but the Share Extension and the Widget are in it and have no need for credentials. The app's own record stays where it is, so an update moves nothing and cannot lose a sign-in. The item also holds the location's name, the Capabilities the extension needs, the names of the fixed folders and the ids of the pinned Documents. The Instance has the last word on what is allowed. Only the app writes these items, as `first_unlock_this_device`, and it deletes those without a location at every start, also leftovers of an earlier install.
- **What the extension notes:** ids, versions and checksums of what it told the system and of changes on their way, and which Documents it changed, for the app to refresh its views. They are in the App Group, without credentials or titles, and go with the location.
- **Nothing else moves.** The upload queue, the cache and the pinned files stay in the app's container, and the extension never touches them. So `AppLocks` need not hold across the two processes.

## Consequences

- There are now two clients to keep up. A change to either API, to signing requests or to the rules for connecting has to be made in Swift as well.
- **One location per Account** (`NSFileProviderDomain`), added on sign-in and removed with all its copies on sign-out. At every start the app adds missing ones and removes leftover ones, so Accounts from before the update get theirs without signing in again.
- **A Document has one id per folder.** On iOS an item has exactly one parent folder, while a Document appears under All documents, its Library, its tags and more. Its id therefore names the folder too: `all/doc/42`, `tag/7/2/doc/42`. Folders keep the ids of `ArchiveEntryId`. A Document opened from two folders is downloaded twice, and a change in one folder has to be signalled for the others.
- **Names are unique within a folder.** The system renames one of two files with the same name itself, whatever their case, and would send that as a new title. So the extension adds the id to the name of the second one: *Bill (42).pdf*.
- **No search of the whole archive.** `NSFileProviderSearching` exists only on macOS. The Files app finds what the system already knows, such as folders opened before. Searching everything stays in the app.
- **App lock: no location while it is on.** The system keeps names and downloaded files itself and shows them without asking the extension, so refusing requests would not close the archive. Turning the lock on removes the locations and their copies. An unlock in the Files app can replace this once a device shows that it hides both.
- **Changes** made in the app are signalled to the system, and those made in the Files app to the running app. There is no push from the Instance: what others change there shows up when the app signals it, at its start or on a refresh. When the extension cannot say what changed, it lets the system list the folder anew rather than report that nothing did. It keeps the state before the last one too, so changes whose report did not arrive are told again. A folder the Instance refuses to list stays as it was and does not hold up the others.
- **Saving does not go through the app's upload queue,** unlike on Android. The system keeps a saved file and tries again when the extension reports that the Instance is out of reach. Such a file shows in the Files app as waiting, not in Uploads. Removing a location deletes files still waiting, so signing out (for its Account) and turning on the app lock (for every Account) say how many there are and ask first.
- **Changed files** become a new version, as on Android. When the Document has another file on the Instance by then, takes no version, or the extension does not know which file was changed, the change is added as a new Document. The revision is noted per folder, as the system holds a copy for each. After a lost answer, the extension checks by the file's checksum that the new version is its own. The Files app gives no way to say so beyond showing both.
- **Where new files go:** into the Library whose folder they are saved in, otherwise into the upload Library. A file saved into a tag or a Saved View is added without it and shows up in All documents.
- **Pinned Documents** are downloaded by the system, instead of copying the app's files, so right after pinning they may not be available offline yet. iOS has no way to keep a file for good (that `contentPolicy` exists only on macOS): when it needs space, it may drop one. So the app asks for them again whenever it publishes the Accounts or signals a change.
- The extension needs an App ID, a provisioning profile, the App Group and the Keychain group, and always the app's own version number.
- `PRIVACY.md` has to name the copies the system keeps.

## To confirm on a device

These rest on documentation only. If one fails, this ADR is amended before the part that needs it is built.

- Memory use while listing a large folder and while loading and saving a large file.
- That Accounts from before the update stay signed in and get their locations.
- Whether `SecPKCS12Import` reads every Client Certificate the app accepts. An Account whose certificate it cannot read gets no location.
- That removing a location deletes its copies, and that files still waiting are counted before.
- That pinned Documents are downloaded, and that asking again for one the system has does not load it twice.
- Whether `notAuthenticated` with a File Provider UI extension gives an unlock that hides names and files until then.
