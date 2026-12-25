# Watched Folders upload in the background through the saved upload queue

Builds on [ADR 0003](0003-talk-to-paperless-ai-or-paperless-ngx-api.md): the background run talks only to the Instance of each Account it uploads for.

A Watched Folder (#218) uploaded new files only when the user tapped "Sync now". Its point is that files arrive without the app being opened, so on Android the app now syncs its Watched Folders in the background (#219). WorkManager (`workmanager` package, MIT) runs a periodic job every 15 minutes, the shortest it allows, while any Account has a Watched Folder. The app also asks for one run on start. Each run starts the Dart entry point `watchedFolderCallbackDispatcher` in a background isolate. That run syncs the Watched Folders of every Account and sends what they queued.

The run works on the same saved upload queue the app shows (`UploadQueueStore`), not on a queue of its own. We considered a separate background uploader that never touches the app's queue. We rejected it because its files would have no progress and no "Try again" row: a file that fails in the background must show in Uploads like any other. So the background run:

- stages each new file and saves it as waiting, with its origin (`StoreUploadQueue`)
- sends the waiting files with the same mapping from upload result to phase as the app (`phaseAfterUpload`), and through the same steps (`QueuedFileSend`)
- leaves a failed file in the queue with its staged copy

The app shows these files when it opens, or at once while it runs. While files upload, a silent notification shows a progress bar.

## Consequences

- Two isolates now write the saved queue, the Watched Folder store and the staged files. `AppLocks` holds named locks across isolates: lock files created exclusively in the app's support directory. A lock its holder never gave back (the process was killed) counts as free once it is two minutes old. `hold` keeps a long action's lock alive. When the lock file keeps failing to be created although nobody holds the lock (such as on full storage), `hold` ends with `AppLockUnavailable`; signing out then deletes the data without the lock.
- `UploadQueueStore.merge` writes only the items a writer changed, under a lock, so neither isolate drops what the other added. The app's `UploadController` keeps what it last wrote and read (`StoredQueueSync`). It takes in an item the background run changed unless it is sending that item itself. With `onlyStored`, the background run does not add back a file the user removed meanwhile.
- Only one isolate sends an Account's queue at a time: whoever holds `uploadSendLock`. The app does not wait for the lock. The background run tells the app when it changed the queue and when it lets go of the lock (`QueueChangeSignal`, a port registered with `IsolateNameServer`), and the app then sends what is left.
- Syncs of one Account never overlap, in the app or the background run (`watchedFolderSyncLock`). Their duplicate check therefore holds across isolates.
- WorkManager's background engine registers only pub plugins, not channels of `MainActivity`. The folder access, the user-installed CAs and the device state (metered network, battery optimisation) moved into the local plugin `packages/paperless_device`, so the background run has them too.
- Each Watched Folder uploads on unmetered networks only, unless the user lets it use mobile data. The periodic job waits for an unmetered network unless some folder allows any. Within a run, on a metered network, the folders that wait for an unmetered one and their queued files are left out; the run checks the network again for each Account and before each file. When only held files are left, it checks a few more times over 15 seconds, so a short loss of Wi-Fi does not end it. The app applies the same rule to queued files (`UploadNetworkRule`), also after "Sync now": the folder's setting wins, and the user can change it in the same menu. Files still queued from a removed folder follow the setting it had, or the one it has once added again. While it holds files in the foreground it checks the network every 15 seconds.
- A run stops starting work after 7 minutes, within WorkManager's 10. The path cache keeps the hashes already read and the saved queue keeps the files not yet sent, so the next run goes on where this one stopped.
- Before sending, the run detects the Account's Capabilities, as the app does on connecting. A key that may no longer upload leaves its files waiting for the app, which says why. The Processing Status of a stored file is then followed when the app opens.
- The progress notification counts files and names none, so it shows nothing the app lock hides. Android 13 and later show it only once the user allows notifications; the app asks when a folder is added.
- Battery optimisation can hold the job back for hours. After adding a folder, the app offers the system's battery optimisation settings when it is optimised. It does not ask to be exempted directly: that needs a permission Google Play restricts.
- Watched Folders stay Android only. iOS lets no app watch a folder in the background. It only grants rare `BGAppRefreshTask` runs, whose timing the system decides, and a folder from the Files app could not be read reliably in them. So nothing is scheduled there.
- Each run builds an Instance client per Account from that Account's credentials (`InstanceClientFactory`, #217), not the active connection's: it uploads for Accounts the app is not switched to.
