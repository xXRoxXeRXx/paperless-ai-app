# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.19.0] - 2026-12-30

### Changed
- On wide screens, such as tablets and many phones in landscape, the tabs are in a navigation rail at the side instead of the bar at the bottom, which leaves more height for your Documents. The menu button is at the top of the rail (#368).
- Buttons change their shape while you press them, as in Material 3 Expressive (#365).
- While something loads, the app shows the morphing loading indicator of Material 3 Expressive instead of a circle. Screen readers now say that something is loading (#362).
- Progress bars have the wavy look of Material 3 Expressive, and the page below no longer jumps when one appears under the app bar (#364).
- Pull to refresh shows the loading indicator of Material 3 Expressive, which takes shape as you pull (#363).
- The menu for adding Documents, the button that jumps to the latest chat message and the check mark of the accent colour move with the springs of Material 3 Expressive (#366).
- The navigation bar at the bottom is lower, as in the current Material 3, so more of the page shows. It grows where a long label needs a second line (#367).
- Emphasised text follows the Material 3 Expressive type scale: small headings in chat answers, the current step while connecting, the app name in the navigation menu and your name on the Instance page are bolder (#370).

### Fixed
- Pull to refresh on the Overview keeps the numbers of all Documents and of the dates in the next 7 days until the new ones arrive, instead of showing a dash for a moment.
- The close icon of the menu for adding Documents has the size Material 3 gives it (#369).
- Paperless-ngx: the app no longer offers to delete a Document that you may not change, neither in the Document list and the opened Document nor after selecting several. Merging offers to move the originals to the Trash only when you may change all of them (#359).

## [0.18.1] - 2026-12-29

### Changed
- Document thumbnails take less memory: the app now decodes them at the size they are shown at instead of at full resolution (#353).
- Profile pictures take less memory: the app now decodes them at the size they are shown at as well (#354).
- Images opened in the Document viewer no longer stay in memory after you close it, so thumbnails need to be loaded again less often (#355).
- Android 11 to 14: the app now draws behind the system navigation bar, as it already does on Android 15 and newer.

### Fixed
- The system navigation bar no longer covers the end of the lists in the Calendar, Metadata, Trash, Share links and past chats, nor the buttons and last rows of sheets such as the filters. In landscape, those lists and the chats also stay clear of a navigation bar or camera cutout at the side.
- In landscape on wide screens, there is no empty strip between the Document list and the opened Document any more when a navigation bar or camera cutout is at the side.
- Android 11 and newer: the icons of the system navigation bar stay readable when the app's light or dark theme differs from the system's.
- Android: scanning a document no longer forces the screen to portrait while the scanner opens, and rotating or folding the device does not interrupt it.

## [0.18.0] - 2026-12-26

### Added
- *Rate the app* in the settings opens the app's page in the store, or the GitHub repository when you installed the APK yourself. Installed from a store, the app may also ask for a review now and then: only after an upload, once you have used it for a while, and never right after something failed (#274).

### Fixed
- iOS: sharing several files with the same name to the app now uploads all of them; the later ones get a number, such as *Scan (2).pdf*. Before, only one of them arrived. The app also no longer leaves temporary copies of shared files behind.

## [0.17.0] - 2026-12-26

### Added
- Android: your whole archive is now in the system's file picker, one location per account. In any app, choose *Paperless-AI* when you attach a file, browse by library, saved view, correspondent, document type or tag, or search, and pick a document. You can also save files from other apps into the archive, and rename or delete documents there. A document you change in another app gets a new version (built-in archive of Paperless-AI, Paperless-ngx 3.0 or newer). With the app lock on, it asks for your screen lock first (#351).
- New accent colour *Indigo*, the colour of the app's logo. You find it in the settings under *Appearance*, right after *System*.

### Changed
- The Overview stands out more: the total of Documents is on a large card in your accent colour, with the new Documents and the next dates beside it. The greeting and *See all* are bolder, your profile picture has a ring in the accent colour, the next upcoming date is highlighted, and the pin on pinned Documents is a small circle in the accent colour's light tone. The icons on chips, such as saved views and active filters, are in the accent colour.

## [0.16.2] - 2026-12-25

### Changed
- The app has a new icon, the same as Paperless-AI Desktop: two leaves in indigo with a sparkle. It replaces the Paperless-AI logo on the home screen, in the Widget and inside the app.

### Fixed
- The original of a split and the originals of a merge now also lose their pin, offline file and Document Chat once your Instance moved them to the Trash, as deleted Documents do. They stay while that is not confirmed or when it failed. Deleting a Document for good in the Trash now also removes a pin and offline file still left on the device. Restoring a Document does not bring them back (#342).
- Switching Accounts while selected Documents are being deleted no longer deletes Documents of the Account you switch to: the app deletes nothing more then. Before, it went on with the remaining ones in the new Account, where the same id is another Document. A message now names the Account you left and says how many Documents were deleted there, or that you should check. A Document deleted there just after the switch also loses its pin and its Document Chat (#335).
- Signing out while the app still saves something for that Account no longer leaves any of it on the device (#335).
- Switching Accounts while a bulk edit runs no longer selects Documents of the Account you switch to. Before, the same ids came back into the selection, where they are other Documents that you could then have edited or deleted (#336).
- A saved view only opens in the Account you saved it in, also when you switch Accounts meanwhile. A Document you pin just before switching is pinned in its own Account, and signing out meanwhile leaves no copy of it on the device (#337).
- Switching Accounts while something is restored or deleted for good in the Trash, or while metadata, notes or share links are changed, no longer changes the lists of the Account you switch to, and shows no error for the request the switch cut off. A Document deleted for good just after the switch still loses its Document Chat in its own Account (#338).
- A chat still being saved while you sign out no longer stays on the device (#339).
- Signing out of an Account while its Paperless-ngx Instance still edits, splits or merges Documents ends the wait for them. Before, the app could go on waiting for that Account until it was closed (#345).
- Files already in a folder when you add it as a Watched Folder are no longer uploaded after you chose *Only new files*, also when the app is closed while it still reads them or one of them cannot be read at that moment. Copies of these files in other Watched Folders are not uploaded either. A folder that cannot be read while you add it is not added, and the app says so (#326).
- A file from a Watched Folder that could not be copied for uploading, for example because the device storage was full, is tried again by the next sync and uploaded once that works. Before, it stayed failed in Uploads without *Try again*. The same goes for files already stuck like this. It keeps the Library it was queued for, and leaves Uploads when your Instance already holds it (#327).
- Edited pages show even when Paperless-ngx takes longer than about five minutes to process them: the app goes on following the edit after the next start or Account switch. Before, it stopped and kept showing the old pages, also in the offline copy of a pinned Document (#328).
- Files of a Watched Folder set to Wi-Fi only are no longer sent over mobile data when the device leaves Wi-Fi during a background sync. They wait in Uploads and go out once you are on Wi-Fi again; folders that may use mobile data go on uploading (#329).
- Signing out no longer hangs when the device storage is full. The app also no longer waits without end to save the upload queue or Watched Folders then: it tries again until there is space, and says so when a change to a Watched Folder did not work (#349).
- When the device cannot replace its copy of a Document after you edited, split or undid pages, for example because its storage cannot be written, the pages can be edited again. Before, the Document could stay in saving until the app was restarted, or *Undo* was reported as failed although your Instance had undone the edit (#350).

## [0.16.1] - 2026-12-23

### Changed
- English texts now write everyday words such as document, library, account and trash in lower case within a sentence; before, both spellings were mixed. Names such as Instance, API Key and Watched Folder keep their capitals (#316).
- The numbers of Sources in chat answers are set in Roboto Medium instead of bold, like other emphasised text in the app (#310).
- Short messages at the bottom of the screen all behave the same: the answer to what you just did shows at once, in place of the message before. Messages from the background, such as a finished merge, wait for their turn, at most 10 seconds behind one with a button such as *Undo* or *View*; before, they could wait without end (#315).

### Fixed
- The privacy policy now describes what the app does today, in English and German: Paperless-ngx Instances, local HTTP, single sign-on, Watched Folders and their notifications, Proxy Headers and Client Certificates. It also says that Google's document scanner on Android sends technical usage data to Google (#303).
- In Chinese, the two messages shown when you may not merge Documents now use the formal address (您) like the rest of the app (#308).
- When a chat cannot be stored on the device, the app logs now say so, without anything from the chat, so you can report it. The conversation goes on as before (#313).
- A chat answered just before you switch Accounts, while the chat history is still loading, no longer ends up in the history of the Account you switch to.
- Edited pages of a pinned Document also show when you closed the app before Paperless-ngx was done with them: the app now follows such an edit to its end after the next start. Before, the pinned Document kept showing the old pages (#325).
- *Open* in the message after a split or merge no longer opens another Document after you switched Accounts: the message goes away with the switch (#324).
- Switching Accounts while a Paperless-ngx Instance still edits, splits or merges Documents no longer affects the Account you switch to: a Document that happens to have the same id there keeps its offline copy and its place in the list, and no message about the other Account's Documents appears. When you return, the app picks up where it left off: it tells you how it went and shows the edited pages. *Undo* no longer acts on a Document of another Account (#302).
- The app and its background sync can no longer both send an Account's upload queue at the same time in a rare case where one took over a lock that the other had just been given (#301).
- Merging, splitting or editing the pages of large Documents gets up to two minutes instead of 15 seconds. If the Instance still does not answer, or the connection is lost on the way, the app no longer claims a failure: it says that the result is unknown, refreshes the Documents and asks you to check them before trying again, so nothing is merged or split twice. Edited pages that the Instance stores only after that still show up by themselves. A merged Document no longer opens over another screen you went to in the meantime; the message offers to open it instead (#300).
- The app logs now mask the values of your Proxy Headers whatever the headers are called, for example `X-Proxy-Auth`. Before, only some names were recognised. Very short values and single ordinary words are masked only right after their header name. No log entry that contained such a value is known (#305).
- On iOS, the copy of a file shared into the app is deleted once the file is queued for upload or dropped, and copies left over from earlier are removed the next time the app starts. Signing out drops shared files that are still waiting, on Android too, instead of uploading them to the next Account (#304).
- Edit pages always loads the current file from the Instance instead of a copy kept on the device, so pages changed elsewhere (for example in the web interface) no longer make it remove, turn or split the wrong pages. If the Document changes while you edit, saving is refused and says so. Without a connection, Edit pages says that it cannot be opened (#299).
- Trying an upload again after a server or gateway error (such as 502 or 504 from a reverse proxy) no longer creates a second Document on Paperless-ngx 3.x when the first attempt was stored after all. The app now looks for the Document first (#298).
- Files of a Watched Folder set to Wi-Fi only are no longer sent over mobile data while the app is open. They stay in Uploads as "Waiting for Wi-Fi…" and go out once you are on Wi-Fi, or when you let the folder use mobile data. *Sync now* on mobile data queues new files and says that they wait. Files you choose yourself are still sent right away (#297).
- Files from a Watched Folder no longer end up in the wrong Account when you switch Accounts or sign out while the folder is still being read. They are left alone and the next sync of the Account the folder belongs to uploads them (#296).
- The app no longer keeps sending requests to a Paperless-ngx Instance that refuses to tell what your Account may do, for example after a permission change or a new proxy rule. It asks once and lets you check again (#292).

## [0.16.0] - 2026-12-22

### Added
- **Chat on Paperless-ngx**: Archive Chat and Document Chat now work with a Paperless-ngx 3.x Instance that has its AI features switched on, when you may view Documents. Chat then shows in the navigation bar between Documents and Share links. Answers list the Documents they come from; tap one to open it. Paperless-ngx answers each question on its own, without the earlier ones, and offers no chat filters (#290).

### Changed
- The navigation bar now has the same tabs on Paperless-AI and Paperless-ngx: Overview, Documents, Chat and Share links. The Calendar and Metadata open from the navigation menu (on Paperless-ngx without AI the bar shows Overview, Documents and Share links).

## [0.15.0] - 2026-12-21

### Added
- **Merge Documents** into one, for example the front and back of a letter scanned separately: select at least two PDFs in the Document list and tap *Merge selected*. A sheet lists them in order; drag them into the order you want (screen readers get move actions). The merged Document takes the details of the first one. On Paperless-AI 4.8.2 or later (Built-in Archive) you can also give it a title, the Documents must be in the same Library, and the new Document opens right away. On Paperless-ngx the Instance names it "… (merged)" and it appears in the list once processed. You can move the originals to the Trash at the same time when you may delete them (#287).
- **Split a Document** into several, for example a batch scan holding several letters: in Edit pages, choose *Split before this page* in a page's menu wherever a new Document should start. Each part becomes a new Document with the details of the original, and you can move the original to the Trash at the same time (when you may delete it). Turning, removing and reordering pages still apply to each part. On Paperless-AI you can open the first new Document right away; on Paperless-ngx the new Documents appear in the list once the Instance has made them (#286).
- **Edit pages** of a Document right on your phone: turn single pages, remove pages such as blank backs, and drag pages into a new order, then save. Thumbnails of every page show what you change, and leaving with unsaved changes asks first. On Paperless-AI 4.8.2 or later (Built-in Archive) the edit becomes a new version of the Document and the snackbar offers Undo. On Paperless-ngx 2.18 or later the Instance processes the change and the Document shows it once done; on 2.x the app warns first that the original is replaced for good. Offered only for PDFs (on Paperless-AI also Office documents and e-mails with an archived PDF) and only when you may change the Document (#285).

## [0.14.0] - 2026-12-20

### Added
- Choose where your uploads go in the Built-in Archive with several Libraries: Settings > Upload Library sends every upload from this device (scan, photo, file, share, "Open with" and Watched Folders) to the Library you pick, per Account. It starts at "Instance default", so nothing changes until you choose, and uploads never ask. The Uploads list names each file's Library and shows the current target above the list, where you can change it. If the chosen Library is deleted or you lose write access to it, uploads still go through to the Instance's default Library and say so (#282).
- Give each Watched Folder its own Library, for example your scanner folder to "Company" while everything else goes to "Home": the folder's menu in Settings has a Library entry, set to "As in the Account" by default. The folder's row names where its files go. If the folder's Library is deleted or you lose write access to it, its files keep syncing into the Instance's default Library and you get one notification for that folder (#283).
- **Quick actions Widget** for the home screen on Android and iOS: *Scan paper*, *Upload file*, *Search Documents* and *Archive Chat* with one tap. On Android a round app button comes first, followed by icon-only buttons, from 2×1 (app and Scan) up to 4×1 (all four), in your wallpaper colours on Android 12+; on iOS it comes in small (Scan) and medium (all four), and on iOS 16+ as a Scan button on the Lock Screen. It offers only what your Account may do, is labelled in the app's language, shows nothing from your archive, and with the app lock on a tap opens the workflow only after unlocking. Signed out, it just opens the app (#284).

### Changed
- On phones, the Overview's three stat tiles now always sit right under the greeting; pinned Documents and pinned saved views follow below them, as on tablets.
- The buttons at the top of the Archive Chat (menu, filters, new chat, history) now sit on a solid background, so messages scrolling beneath no longer show through them.
- The search bar on the Overview and in Documents keeps the page's background colour when it slides back in after scrolling, instead of turning a slightly different shade.

## [0.13.0] - 2026-12-20

### Security
- Single sign-on to Paperless-ngx offers only identity providers whose OpenID configuration the app reaches over HTTPS and without credentials in its address; others, which the app could not sign in with anyway, are no longer listed.
- The app log now also masks the values of `Cookie` and `Set-Cookie` headers, which can hold the session of a Paperless-ngx sign-in.
- On iOS, the app only reads shared files from the folder its Share Extension copies them into. A share that points at any other file on the device, such as one of the app's own files, is reported as unreadable instead of being uploaded.

### Changed
- Allow local HTTP now works with any address that leads into your home network or VPN, such as a Tailscale name like `nas.tail1234.ts.net`, a NetBird or ZeroTier name, or your own domain that points to a home network address. The app checks the address it actually connects to instead of the name. An address that leads to the internet still needs HTTPS: the app refuses it before sending anything. Single sign-on over plain http works only with the Instance's IP address, because the browser looks up names on its own (#288).

### Fixed
- Downloading many selected documents as a ZIP archive no longer risks the app being ended on Android: the archive is saved straight from the device's storage instead of being read into memory first. On iOS, which still needs it in memory, an archive larger than 256 MiB is not saved; the app says so and asks you to select fewer documents.

## [0.12.1] - 2026-12-18

### Security
- On Android, files shared into the app or opened with it are copied into a folder of the app's own before anything reads them, and only files from that folder are uploaded. A file another app hands over in an unusual way, a file larger than 512 MiB, one that would nearly fill the device's storage, one that stops arriving for a minute or takes longer than 15 minutes, and files past the first 200 of one share are reported as unreadable instead. A copy is deleted once its file is queued for upload or dropped, and any left over the next time the app starts (GHSA-626p-fpm4-c2xp).

### Fixed
- Files shared into the app while the app lock is on no longer upload before you unlock: they wait, also when they started the app, and upload right after you unlock (#275).
- A link in a custom field of type URL opens only when it is a web link (`http` or `https`). Other values, such as `intent:` or `file:` links or another app's link, show as text without the open button, and the app never hands them to another app (#276).
- The app log now also masks the values of Proxy Headers such as `CF-Access-Client-Id`, `CF-Access-Client-Secret`, any header or field whose name ends in `secret` (such as `X-Proxy-Secret` or `client_secret`), and a Paperless-ngx token written without its header (#277).

## [0.12.0] - 2026-12-18

### Added
- The app now speaks ten languages: French, Spanish, Italian, Dutch, Polish, Portuguese (Brazil), Chinese (Simplified) and Japanese join English and German, with dates, numbers, amounts and plural forms formatted for each language. On Android 13+ and iOS the app lists all ten languages in the system's per-app language setting. Portuguese variants such as `pt-PT` use Portuguese (Brazil), Simplified Chinese variants use Chinese (Simplified), and Traditional Chinese and other languages stay on English (#269).
- On Android, watch a folder on your device, such as the one your scanner app saves to: Settings > Add Watched Folder lets you pick a folder in the system folder picker and binds it to the active Account. When the folder already holds files, the app says how many and asks whether to upload them or only files added from now on. "Sync now" uploads new files from the folder and its subfolders at any depth; hidden files and types the app cannot upload are skipped. Each file is uploaded once per Account: moving or renaming it, or deleting its Document on the Instance, does not upload it again, while a file whose content changed is uploaded as a new Document. Uploads show in Uploads with the folder they came from. The app only reads the folder and never changes, moves or deletes your files. Signing out deletes the Account's Watched Folders from the device (#218).
- Watched Folders now upload by themselves: about every 15 minutes, even while the app is closed, and when the app starts, the app looks through the Watched Folders of every Account and uploads their new files. A notification with a progress bar shows the upload and names no file. A folder uploads on Wi-Fi only unless its menu lets it use mobile data too. A file that fails shows in Uploads with "Try again"; one you cancel or remove there is not uploaded from a Watched Folder again. After adding a folder, the app asks to allow notifications and, when battery optimisation may hold the uploads back, offers to open its settings (#219).
- A Watched Folder no longer uploads a file the Instance already holds, such as one uploaded from the web or another device: before uploading, the app asks the Instance, and such a file only counts as uploaded. This works with Paperless-AI 4.9.1 or newer and with Paperless-ngx; on older Paperless-AI versions, and in Companion Mode in front of Paperless-ngx 2.x, the Instance's answer to the upload decides as before (#220).
- Each Watched Folder shows its state, when it last synced and how many of its files wait to be uploaded. A switch pauses a folder and resumes it, keeping its setup. A folder the app can no longer read (its access was revoked, or it or its storage is gone) shows as not reachable and stops syncing, with one notification; "Grant folder access again" opens the folder picker at it and resumes it without uploading anything twice. When an Account may no longer upload, or its Instance rejects its sign-in, the app pauses its Watched Folders with one notification, and you resume them once that is fixed. While the app lock is on, these notifications name no folder (#221).
- A file from a Watched Folder that failed to upload, because the network dropped or the Instance answered with an error, is uploaded again by the next background run; the retry carries the same idempotency key, so it creates no second Document where the Instance supports that. After the same file failed in 3 runs in a row, or the Instance could not be reached in them, one notification says so, and the app keeps trying. A file the Instance rejected, such as one of a type it does not take, is never uploaded again, and one it reports as a duplicate counts as uploaded. While the app lock is on, the notification names no file and no folder (#222).
- A Watched Folder can tag every upload from it with the device's name: the last step of adding a folder, and Device tag in its menu, offer the option (off by default) with the name the device has in its settings, or its model, which you can edit. Paperless-AI is sent the name and makes the tag when it is missing; as it takes several tags separated by commas, a comma in the name becomes a space. On Paperless-ngx the app uses an existing tag of that name or adds one that matches nothing by itself; without the permission to add tags, only an existing tag can be used. When that tag is deleted on Paperless-ngx, uploads go on without it and the folder says so; the app does not make it again in the background. Files you choose yourself are never tagged (#223).
- On iOS, share every file type the app uploads into it, not only PDFs and images: Office and OpenDocument files, text, Markdown and CSV files, HTML pages and e-mails, for example from Mail or Files. A text snippet, a selection or a web page from Safari does not offer the app. A photo from Photos is handed over as JPEG rather than HEIC when Photos offers both (#273).
- Upload Office and OpenDocument files (Word, Excel, PowerPoint, RTF), text, Markdown and CSV files, HTML pages and e-mails saved as `.eml`, besides PDFs and images. The file picker shows them, and on Android the share menu and "Open with" offer the app for them. The app sends every such file and the Instance decides: Office files need the Office converter on Paperless-AI or Tika on Paperless-ngx, and a file the Instance refuses shows its reason in Uploads. On Android, plain text files and `.eml` files come in through "Open with" and the file picker, not the share menu, so the app is not offered for every shared link. (#271).
- On Android, the app is offered in "Open with" when you tap a PDF or an image, for example a mail attachment, a download or a file in a file manager. The file is uploaded to the active Account just like a file shared into the app. The app does not make itself the default viewer (#270).
- Save the search, filters and sort of the Documents tab as a Saved View on the Instance with Save as view, after the filter chips while something narrows the list. The new view opens right away and shows up in the web interface too. On Paperless-AI it can go in the navigation and be shared with a Library. Views in the navigation (on Paperless-ngx: in the sidebar) are also on the Overview, one tap away. Rename and delete your own views from the Saved Views sheet; deleting asks first. Saving needs an API Key with a user and write access on Paperless-AI, and the permission to add saved views on Paperless-ngx; renaming and deleting there need their own permissions (#268).
- Open the Saved Views of the Instance in the Documents tab. Saved views lists your own views and those shared with you, the ones in the navigation or sidebar first, and shows the Documents of the view you pick, filtered and sorted exactly as on the Instance, also by filters the app has no controls for. The view's name shows above the list; leaving it returns to your earlier filters. On Paperless-ngx, a view that uses a filter the app cannot apply yet is listed but cannot be opened. Saved Views are read on Paperless-AI with an API Key that belongs to a user, and on Paperless-ngx with the permission to view saved views (#267).
- Connect to an Instance behind a server that requires a client certificate (mutual TLS), such as nginx, Caddy, Traefik or HAProxy with client authentication. Under Advanced sign-in options, Client certificate takes a PKCS#12 file (.p12 or .pfx) and its password, checks it on the device and shows its subject and expiry. The app presents it in every connection to the Instance and keeps it in the device's secure storage; the Instance page shows its subject and expiry. When the server asks for a certificate, the connect screen says so and opens the options (#265).
- Edit the Custom Fields of a Document. Edit details lists the Document's Custom Fields with an input that fits each type (text, long text, number, amount in the field's currency, date, yes/no, link, choice) and adds a field of the Document's Library the Document does not have yet. On Paperless-ngx a value can also be cleared and a field removed. Only changed fields are sent; when Paperless-AI does not take a value, the app shows its note after saving, and when Paperless-ngx refuses one, nothing is saved and the app names the field. Document link fields stay read-only (#266).

## [0.11.0] - 2026-12-15

### Added
- Show and change the storage path of a Document on Paperless-ngx and in the Built-in Archive of Paperless-AI. The details show its name, Edit details picks one of the existing storage paths of the Document's Library or none, and the Document list filters by storage path (by one on Paperless-AI). Edit selected sets the storage path of several Documents at once on Paperless-ngx and on Paperless-AI 4.11.0 or later, when they share one Library. Storage paths stay hidden in Companion Mode and wherever none exist (#263).

### Fixed
- On Paperless-ngx, users who are not superusers no longer see uploads, editing, Document Notes, Share Links, the Trash and tag, correspondent and document type management reported as *Missing permission* although their permissions allow them. Paperless-ngx lists permissions without the `documents.` prefix, which the app did not recognise (#264).

## [0.10.0] - 2026-12-14

### Added
- Sign in to Paperless-AI 4.10 or later with single sign-on. When the Instance lets apps use it, the sign-in step shows its single sign-on button; the sign-in runs in the system browser, you confirm the app there, and the app gets a personal API Key for the device. An admin allows the app under Settings, Sign-in, Apps that may sign in with single sign-on, with the address `io.github.xxroxxerxx.paperlessai:/oauth/callback`; if the browser is closed without an answer, the app shows this address with a copy button (#261).
- Sign in to Paperless-ngx 3.0 or later with single sign-on. The sign-in step shows a *Sign in with …* button for every OpenID Connect provider the Instance offers. The sign-in runs in the system browser, and a two-factor code of Paperless-ngx is asked for afterwards if the user has one. An admin makes the provider's client for Paperless-ngx a public client with PKCE and allows the redirect URI `io.github.xxroxxerxx.paperlessai:/oauth/callback`; until then the app explains this and the API Token still works (#260).
- Sign in to a Paperless-AI Instance with a pasted API Key, for users on single sign-on without a password. The sign-in step offers it next to username and password and says where to create a key in Paperless-AI. When the Instance has password sign-in turned off, the app switches to the API Key by itself instead of showing an error with no way forward (#259).

### Changed
- Signing out of an Account that uses a pasted Paperless-AI API Key, or signing in again as the same user, no longer revokes that key on the Instance, so scripts, other devices and other apps that use it keep working. The sign-out confirmation says that the key stays valid and where to revoke it. Keys the app was issued by a sign-in are still revoked (#262).
- The API Token field for Paperless-ngx explains more clearly where to find the token: under My Profile in the user menu, where it can also be generated (#259).

## [0.9.2] - 2026-12-13

### Fixed
- Retrying an upload to Paperless-ngx after its answer was lost (a timeout or a dropped connection) no longer stores the file twice on Paperless-ngx 3.x, which keeps duplicates by default. Before sending the file again, the app checks whether the Instance already holds it, and if so shows the upload as stored with that Document (#225).
- An upload that Paperless-ngx refuses as a duplicate shows as skipped instead of failed on Paperless-ngx 3.x with API version 10. The row now opens the Document that already holds the file, on every API version where Paperless-ngx names it (#224).

## [0.9.1] - 2026-12-13

### Added
- Connect to an Instance behind a reverse proxy that checks its own credentials, such as Authelia or Cloudflare Access. Under Advanced sign-in options, Proxy headers takes header names and values that the app sends with every request, kept in the device's secure storage. The Instance page lists their names. When the proxy redirects the app to its sign-in page, the connect screen says so and opens the options (#257).

## [0.9.0] - 2026-12-13

### Added
- The Document list remembers its sort order. The order last picked in the sort menu is still there after the app is closed and opened again, and after switching Accounts. Search, filters and the Library still start empty (#256).
- A quiet note under the latest answer in the Archive Chat and the Document Chat says that the answer is AI-generated and may contain mistakes, and asks you to check important details in the Sources. It appears once the answer has arrived or was stopped.

### Changed
- Android's back button on the Documents, Chat, Calendar, Metadata or Share links tab now leads to the Overview instead of closing the app. The tab you leave stays where it was. An open Document, the selection of several Documents or the navigation menu closes first. Back on the Overview still closes the app (#255).
- Android 14 and later show where the back gesture leads while you swipe: the Document list behind an open Document, or the home screen when back closes the app from the Overview. A back swipe no longer closes a Document left open in the Documents tab while another tab, a page or a dialog is in front of it (#258).

### Fixed
- Connect to an Instance behind an internal CA installed on the device. With a user-installed CA certificate, every request after the connect screen's first check failed with "cannot be reached" (#254).

## [0.8.1] - 2026-12-12

### Added
- Open the app logs from the connect screen with the bug icon at the top right, also before signing in.

### Fixed
- Log the underlying cause (such as a failed host lookup or a TLS error) when the Instance cannot be reached or its certificate is rejected, to find the reason for connection problems with an internal CA (#254).
- Send a long question of several lines in a chat at a large text size. The message field now grows no taller than a third of the screen above the keyboard and then scrolls inside. Its corners no longer cut off the text or hide the send button (#249).
- Show every label of the switches at the top of the Metadata screen, the filter sheets and the theme choice in full at a large text size or on a narrow screen. Before, the labels were cut off and the selected one could show as an empty pill. When the labels do not fit side by side, the row now scrolls sideways, fading at the edge where more lies beyond (#235).
- Keep the field being typed in and the step's main button (Next, Sign in, Verify) above the keyboard in the connect flow. The page now scrolls them into view when the keyboard opens and when the focus moves to the next field. Before, at a large text size, on a small screen or on a tablet, the keyboard covered the Password field and the Sign in button (#234).

## [0.8.0] - 2026-12-12

### Added
- Connect to an Instance in the home network or a VPN over plain HTTP: turn on Allow local HTTP under Advanced sign-in options below the address. It works only for local addresses (such as 192.168.x.x, Tailscale's 100.x.x.x, `.local`, `.lan`, `.home.arpa`, `.internal` or a name without a dot) and only when `http://` is typed out; any other address still needs HTTPS. The Instance page marks such an Account as Unencrypted (HTTP) (#253).
- Upload photos from the device's photo library with Upload photo in the add button's menu on the Overview and the Documents tab: the photo library on iOS (no photo permission needed; photos arrive as JPEG), the system's image chooser such as Photos or Gallery on Android. Several photos can be chosen at once.
- Delete a single past chat from its action menu (⋮) in Past chats, with Undo; swiping the chat away still works as a shortcut.
- Print a Document from the detail screen's overflow menu through the system print dialog (AirPrint on iOS, the Print Framework on Android), with a Paperless-AI or a Paperless-ngx Account. A PDF prints as it is; an image prints scaled to fit the paper, a multi-page TIFF with every page and an animated GIF with its first frame. Other file types do not offer Print.

### Fixed
- Connect to an Instance whose certificate comes from an internal CA on Android once that CA's certificate is installed on the device (Settings > Security > Encryption & credentials), instead of failing with "certificate is not trusted". The certificate is still checked; the app now trusts user-installed CAs besides the system ones. A CA installed while the app is open counts after a restart (#254).
- Focus the chat's message field from a tap anywhere on its pill, not only on the line of text: its touch target is now the full 56dp height.
- Read PDF pages to screen readers in the app's language ("Seite 2" in German) instead of always in English.
- Show every cell of a wide table in a chat answer: the table scrolls sideways under a scrollbar that stays visible, and long cells wrap instead of running off the screen.
- Turn citations in full-width brackets, such as `【3】`, into tappable Source badges in chat answers, like `[3]`, instead of leaving them as raw text.
- Fade out the edge of the Source chips under a chat answer while more Sources lie beyond it, so every Source the answer cites can be found in the row.
- Copy and Share a chat answer as plain readable text instead of raw Markdown: no `**` or heading markers, lists with bullets or numbers, links with their address, and each table row as one line of `Header: value` pairs.
- Show the active Archive Chat filters just above the message field in every state of the chat, instead of only at the top of the conversation, where a filter set in a longer chat was out of sight.
- Keep the latest answer of a chat in view when the keyboard opens, instead of letting it slide behind the message field, where a stopped answer looked as if it had lost its text.
- Leave the Document title room in the app bar of the Document detail on a phone: Search and Notes (with the number of notes) move into the More menu there, so the title is no longer cut to a few letters.
- Remove the connection error in the first step of connecting as soon as the Instance URL is edited, instead of keeping it beside the corrected address until Next is tapped again.
- Say in the delete dialog that a Document moves to the Trash and can be restored from there, on the Built-in Archive, in Companion Mode and on Paperless-ngx, instead of warning that it is deleted for good. Only an Instance without a Trash still gets the "permanently" warning, and every dialog quotes a name the same way.
- Say that the device has no camera the document scanner can use, instead of closing the app, when Scan document is chosen on an iPhone or iPad without one (such as the iOS simulator). The app now checks this before it asks for camera access.

## [0.7.0] - 2026-12-11

### Added
- Connect to a Paperless-ngx Instance (2.16.0 or newer) as well as Paperless-AI: the app recognises which one an address runs, signs in with username and password (with a two-factor code if needed) or a pasted API Token, browses, searches, filters (with exact counts) and opens its Documents, adds Documents to it by upload, scan or sharing into the app and follows their processing, and edits (title, created date, correspondent, document type, tags) and deletes Documents (also several at once: add or remove tags, set the correspondent or document type), downloads several Documents as one ZIP of their original files, reads, adds and deletes Document Notes, restores Documents from its Trash or deletes them forever, creates, lists and revokes Share Links (also in the overview of all links), shows Custom Fields, and creates, renames, recolours and deletes tags, correspondents and document types (warning when a tag's child tags go with it), as the user's permissions in Paperless-ngx allow. Functions Paperless-ngx does not offer through the app yet, such as chat and the Calendar, are left out, Metadata and Share links take their places in the navigation bar, and the Accounts and the Instance page name each Account's Instance type. The app speaks Paperless-ngx API version 9 or 10, whichever the Instance offers, so it keeps working once Paperless-ngx drops version 9.

### Fixed
- Upload files shared from other apps only when the Account may upload: otherwise they are not added to the upload queue and the app says why, and a share that arrives while the app is still checking what the Account may do waits for that check.
- Hide Ask about this document for a Document that was deleted or can no longer be read, like the other actions of its app bar.
- Show an uploaded Document in the Document list, the recent Documents and the counts on the Overview as soon as it is stored, and update them again with its title, tags and other details once processing ends, instead of only after a manual refresh.
- Delete every file prepared for upload when the Account switches while several files are being added, instead of leaving the ones prepared first on the device.
- Stop the connect steps from spinning for good when something fails in the app rather than at the Instance, such as the device's secure storage while signing in: the step now shows an error and the user can try again.
- Ask for the fingerprint, face or device PIN only once when the Lock the app switch is tapped twice quickly.
- Keep an Archive Chat whose answer ended just before tapping New chat: the new chat no longer takes over its place in the chat history and overwrites it.
- Delete the files handed to other apps when signing in to another Account, as switching Accounts already did, and stop an upload still running when signing out of the last Account from saving to the upload queue after it was deleted.
- Keep the fields and buttons of sheets, such as Edit details, Notes, the filters and the option search, above the keyboard instead of behind it.
- Free the memory the Document text preview in Details used to measure the text each time it was drawn.
- Stop a bulk edit from reporting an error when the selection ended while its picker was open, and finish signing out (to the next Account or the start screen) even when the Instance screen was left before signing out was done.
- Open the scanner from the Scan paper Shortcut only when the Account may upload: a Shortcut left over after the upload permission was removed or the Account switched no longer starts a scan that cannot be uploaded, and on a cold start the scan waits until the app knows what the Account may do.
- Show why the Share links overview is not available, instead of a load error, when it is opened without the Capability, for example after an Account switch or a recheck that removed the permission.
- Keep the upload queue of each Account separate when switching Accounts while a Processing Status check or an upload is still running: their results no longer change or save the other Account's queue.
- Keep a past chat in the Account it belongs to: undoing a chat deletion after switching Accounts, or a chat saved just before a switch, no longer writes it into the other Account's chat history.
- Mask API Keys, auth headers, passwords, tickets, tokens, query strings, file paths and the parsed text of format errors in the app logs, so an exported log no longer leaks them, and log only the error type when a file waiting to upload cannot be staged, saved or deleted.
- Keep Reminders on the lock screen free of dates and Document titles when the app lock is turned on while Reminders are still being scheduled, and schedule Reminders again after the notification system failed to start once.
- Keep saving chat history, pinned Documents and files waiting to upload when they cannot be excluded from the iOS device backup, as the app logs already did.
- Refresh the Documents filter counts after deleting Documents, restoring them from the Trash, or renaming or deleting tags, correspondents and document types.
- Refresh the Calendar and the upcoming dates on the Overview after editing a Document, so they show its new title and date.
- Keep the Reminders scheduled earlier when Capability detection fails, for example on an offline app start, and never schedule Reminders from the Account switched from.
- Show an Account's new username or display name on the Accounts screen right away, instead of only after switching Accounts or restarting the app.
- Keep a deleted Document or revoked Share Link out of its list when the next page was still loading, and stop a refresh from mixing in a page of the list before it.
- Stop the Document list, the Trash and the Document details from showing the tag and correspondent names or thumbnails of the Account switched from while those of the new Account are still loading: the rows show at once, with a placeholder where their tags and correspondent go until the names are there.
- Load a Paperless-ngx Instance's Documents and names much faster: each list of tags, correspondents, document types and Custom Fields comes in one answer instead of pages of 500, the counters on the Overview no longer read every name a second time nor ask the Instance to count per tag, and Document lists leave out each Document's text, notes and permissions, which no row shows.

## [0.6.0] - 2026-12-05

### Added
- **German localization** (`de`) across the entire app.
- **Share links overview** across all Documents on Paperless-AI 4.9.0+ (Built-in Archive with share links switched on): open *Share links* from the navigation rail to audit active and expired Share Links across your writable Libraries, open their Document, copy or share active links, and revoke links with confirmation.
- **iOS Share Extension** target and entitlements for sharing files directly into the app on iOS.

### Changed
- Move app bar icons (navigation menu, user avatar, semantic search) outside the Overview and Documents search fields and centre the search bar text.
- Move Instance details and Sign out from Settings into the Accounts screen and remove the redundant Settings entry from Accounts.
- Use regular Roboto font instead of monospace for URLs and version strings.
- Use native Android calendar intent when adding a Calendar date to the device calendar and remove the redundant Calendar app bar title.

### Fixed
- Align the navigation rail menu button to the exact same position across all four top-level tabs (Overview, Documents, Chat, Calendar) on compact and expanded screens.
- Preserve rounded segment corners on selected list items and keep cached account avatars when switching accounts.
- Hide raw share link URLs in the Share links overview and ellipsize single-line rows.

## [0.5.0] - 2026-12-02

### Added
- **Two-column Overview layout** on tablets and landscape screens (`>= 840dp`): arranges pinned and recent Documents beside upcoming Calendar dates and recent chats in a unified scrollable view, while centring the Overview search bar at reading width.
- **Pinned Documents** on the Overview: pin a Document from its overflow menu to keep it in a compact horizontal quick-access strip on the Overview together with an offline copy of its file and thumbnail (stored per Account in persistent app storage, excluded from device backups, and removed when unpinned, deleted, or signing out).
- **Reminders** for Calendar dates: turn them on in Settings to get a notification on this device 1, 3 or 7 days before each upcoming date (at 9 in the morning), and tap it to open the Document. The app asks to allow notifications only when you turn them on. With the app lock on, Reminders say only that a date is coming up, never what it is. They follow the active Account and are removed when you sign out or the Instance stops looking for dates.
- **Add to calendar** on each Calendar date: hands the date to your calendar app as an iCalendar file through the share sheet (all-day, or an hour from its time), with the Document it comes from in the description. No calendar permission needed.
- **Custom Fields** in a Document's Details: each value is shown under its field name, formatted for its type (numbers, amounts with currency, dates and Yes/No in your language, the label of a choice, linked Document ids), with a button to open links. Documents without Custom Fields show no extra group.
- **Recent searches**: the Documents search field offers your last keyword searches when you tap into it (narrowed to the words you type), and the semantic search sheet offers your last questions before you search. Tap one to search it again, remove single ones or clear them all. They stay on the device, per Account, and are deleted when you sign out.
- **Document Notes** for Documents in the Built-in Archive on Paperless-AI 4.8.1+: open Notes from the Document detail app bar (with a count badge when notes exist) to read notes with selectable text, add notes where your API Key and Library role allow it, and delete notes with confirmation.
- **Shortcuts** on the app icon (long-press): *Scan paper*, *Search Documents* and *Archive Chat*, each with its icon in the app's accent (the system colour on Android 12+), open their workflow directly. Only what the active Account's Capabilities allow is offered, and with the app lock on a Shortcut opens only after unlocking.
- **Several Accounts**: tap the user avatar on the Overview to see every Account on the device, switch to another one, or add one (another Instance, or another user on the same Instance). Each Account keeps its own cached files, chat history and uploads; signing out removes only the active Account and continues with the next one.
- **Edit details** of a Document from its overflow menu: change the title, created date, correspondent, document type, tags and (Built-in Archive) Library, where the API Key has the `write` scope and write access to the Library.
- Multi-select **Edit selected** menu on the Documents overview to add or remove tags and set the correspondent or document type of all selected Documents at once; Documents that could not be changed stay selected.
- **Share links** for Documents on Paperless-AI 4.8.1+ (Built-in Archive with share links switched on): create public links valid for 1 day to 1 year or until revoked, to the archived PDF or the original file, and list, copy, share and revoke them from the Document's overflow menu.

### Fixed
- Files shared to the app after signing out were not uploaded once signed in again.

## [0.4.0] - 2026-12-02

### Added
- Dedicated **Uploads** destination at the top of the modal navigation rail with a live badge for active/failed uploads, a subtle status dot on the menu button, per-item cancel/retry/remove actions, and a persistent upload queue with local file staging across app restarts.
- Multi-select **Download** action on the Documents overview to download selected Documents (original files) as a single `.zip` archive with progress and cancellation on Paperless-AI 4.8.1+ Instances.
- Metadata management screen accessible from the modal navigation rail (above Trash) to browse, search, create, rename/edit (including tag colours), and delete Tags, Correspondents, and Document Types, respecting Library scoping and `Capabilities`.
- Trash (Recycle Bin) view accessible from the modal navigation rail (Built-in Archive) to inspect soft-deleted Documents with deletion metadata, restore single or multiple Documents, permanently delete Documents, or empty Trash with confirmation.
- Material 3 Expressive modal expanded navigation rail (`AppModalNavigationRail`) accessible from all top-level tabs and via edge swipe, with a Paperless-AI logo & wordmark header and 3/4 width on smartphones.
- In-document text search for PDFs in Document detail with match highlighting, match count (`1 / N`), and previous/next match navigation.
- Jump directly to the cited page and highlight the cited passage when opening a PDF Document from a Chat Source.

### Changed
- Invert light-mode surface hierarchy to match Gmail Material 3 Expressive (`surfaceContainer` page canvas with `surfaceContainerLowest` cards, segmented lists, and search bars).
- Streamlined file upload, document scanning, and share-sheet intake to upload directly without a manual metadata form (showing a brief Snackbar with a "View" action to open the Uploads status screen).
- Indicate approximate filter facet counts with a `~` prefix in the Document filter sheet (for example in Companion Mode on large archives).
- Show a dedicated temporarily-unavailable message for HTTP 502, 503, and 504 responses so upstream outages (such as Paperless-ngx behind Paperless-AI in Companion Mode) are clearly reported.

### Fixed
- Send metadata names, `documentType`, and `libraryId` accurately when uploading to Paperless-AI.

## [0.3.0] - 2026-11-30

### Changed
- Standardize swipe-to-delete behavior across the Documents and Chat History lists using a shared `AppSwipeToDelete` wrapper, and align the Start screen brand mark with the `brandMarkLarge` token.
- Derive upload Processing Status tracking directly from `Capabilities.canTrackProcessing`, remove unused `TagMatch` modes, and tighten internal test surfaces.
- Update GitHub Actions workflows to Node 24 action versions and align design documentation and `GLOSSARY.md` with the current app behavior.

### Fixed
- Use the standard bottom sheet layout and segmented list in the Upload tag picker sheet.

## [0.2.0] - 2026-11-29

### Added
- Compact, clickable archive stats strip on the Home screen showing total documents, documents added in the last 7 days, and upcoming calendar items in the next 7 days.
- Generate a CycloneDX SBOM and signed SLSA build provenance attestation in the Android release workflow.

### Changed
- Isolate shared hand-over files into their own cache folder cleared on disconnect/reinstall, and rely on OS-managed cache eviction instead of an in-app 500 MB cap.

### Fixed
- Require device authentication before disabling the app lock (while still allowing disable when the device has no screen lock).
- Explicitly disable cleartext HTTP traffic in the Android manifest (`android:usesCleartextTraffic="false"`).
- Route uncaught crash logs through `AppLogger` with truncation and exclude local log files from iOS device backups.
- Enforce `FLAG_SECURE` on Android 8–12 when app lock preview hiding is enabled, preventing OS recents snapshots and screenshots.
- Lock the app on return from background if the system clock moved backwards.
- Revoke freshly issued API Keys on the Instance when post-sign-in verification fails.
- Validate session avatar paths and sanitize shared file extensions while enforcing cache boundaries.
- Preserve entered upload draft metadata (title, date, Library, tags, correspondent, and document type) when navigating away from the upload form or receiving additional shared files.
- Clear pending uploads on fresh reinstall alongside other local Instance stores, record transient sign-in and connection errors in App logs, and show a retryable error state on the App logs screen when reading local logs fails.
- Never fail document deletion when cleaning up local chat history encounters an error.

## [0.1.0] - Initial Beta

### Added
- HTTPS Instance connection with username/password sign-in (including two-factor authentication); the issued API Key is stored in platform Keychain / Keystore, with automatic Capability detection.
- Dashboard with quick search, archive status, and recent chat access.
- Document browser with sorting, filtering, Library scoping, keyword and semantic search, PDF viewer, external sharing, and local cache (up to 500 MB).
- Streaming Archive Chat (with optional date range, correspondent, and document type filters) and per-Document Chat with cited Sources and local-only history.
- Multi-file PDF and image upload with metadata fields, idempotent retries, share-sheet intake, and foreground Processing Status tracking.
- Camera document scanner through the system scanner (ML Kit / VisionKit): edge detection, perspective correction, page review and PDF assembly happen there; the app uploads the resulting PDF.
- Biometric app lock, Light/Dark/System themes (Material 3), and English + German localization.
- GitHub Actions CI (`flutter analyze`, `flutter test`) and tag-triggered Android release workflow.
