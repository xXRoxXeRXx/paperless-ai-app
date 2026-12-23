# Paperless-AI Mobile App

A community mobile client (iOS and Android) for Paperless-AI and Paperless-ngx. It lets people browse, search, upload and chat with the documents held in their own Paperless-AI archive, or browse, search and upload those of their own Paperless-ngx server, and chat with them where its AI is switched on.

## Language

**Instance**:
One self-hosted Paperless-AI or Paperless-ngx server that the app connects to, identified by its URL.
_Avoid_: Server, backend, host

**Instance Type**:
Which software an Instance runs: Paperless-AI or Paperless-ngx. The app detects it from the URL and keeps it on the Account. A Paperless-AI Instance in Companion Mode is still of the Instance Type Paperless-AI; only a direct connection to a Paperless-ngx server is of the Instance Type Paperless-ngx.
_Avoid_: Backend type, server type, flavour

**Built-in Archive**:
The operating mode of a Paperless-AI Instance in which it stores the documents itself.
_Avoid_: Native mode, standalone mode

**Companion Mode**:
The operating mode of a Paperless-AI Instance in which the documents live in a separate Paperless-ngx system and the Instance acts on top of it. The app talks only to the Paperless-AI Instance then, never to the Paperless-ngx system behind it; that is what sets it apart from a Paperless-ngx Instance.
_Avoid_: ngx mode, sidecar mode

**Document**:
A single archived file together with its extracted text and metadata, held by the Instance.
_Avoid_: File, scan, item

**Library**:
A named collection of Documents inside the Built-in Archive. Access to Documents is granted per Library. Companion Mode has no Libraries.
_Avoid_: Folder, collection, workspace

**Upload Library**:
The Library every upload from this device goes to for one Account, chosen in Settings and kept on the device; by default the Instance's default Library. A Watched Folder may choose its own instead. Built-in Archive only.
_Avoid_: Target folder, default Library (that is the Instance's)

**Archive Chat**:
A conversation in which the user asks questions across all Documents they may read and receives an answer grounded in cited Sources.
_Avoid_: Global chat, search chat

**Document Chat**:
A conversation about one single Document.
_Avoid_: Single chat, file chat

**Source**:
A Document cited in a chat answer as evidence, shown with the passage it was drawn from. Paperless-ngx names only the Document, without the passage.
_Avoid_: Reference, citation, hit

**Capabilities**:
What a given Instance allows the app to do, derived from its Instance Type, its archive mode and the permissions of the API Key or API Token in use. The app hides functions the Capabilities do not cover.
_Avoid_: Features, permissions, feature flags

**Calendar**:
The appointments, due dates and deadlines the Instance found in Documents, each tied to the Document it comes from. Available only when the Instance has date recognition switched on.
_Avoid_: Events, agenda (a Reminder is a notification about a Calendar date, not the Calendar)
In code, one entry is a CalendarEvent (and CalendarEventItem, UpcomingEvents), mirroring the events field of the Instance's calendar API. That is an accepted internal name; UI copy and prose still say Calendar, never Events.

**Reminder**:
A notification on this device that comes a chosen number of days before a date in the Calendar of the active Account and opens its Document when tapped. Reminders are scheduled by the app itself, never by the Instance; with the app lock on they do not say what the date is.
_Avoid_: Alert, push notification, deadline notification

**Share Link**:
A secret, public URL through which people without an account may open one Document, until it expires or is revoked. Available in the Built-in Archive and on a Paperless-ngx Instance, not in Companion Mode.
_Avoid_: Public link, share URL

**Saved View**:
A named filter and sort order for the Document list, stored on the Instance for a user (on Paperless-AI optionally shared with a Library), and opened in the app as a filtered Document list. The app sends its filter as the Instance stores it, never combined with the app's own filters or search. Made in the web interface or in the app, from the Document list's current search, filters and sort.
_Avoid_: Saved filter, saved search, smart folder

**Processing Status**:
Whether an uploaded Document is still pending, processed, failed or skipped on the Instance.
_Avoid_: Upload state, OCR state

**Account**:
One sign-in of the app: an Instance together with the API Key or API Token of one user there. The app can keep several Accounts on the device and works with one, the active Account, at a time; each keeps its own local data.
_Avoid_: Profile, login, connection

**Watched Folder**:
A folder on this device, with its subfolders, bound to one Account, whose new files the app uploads to that Account's Instance. Android only. A file counts as uploaded by its content (SHA-256): the Account's upload record keeps it from being uploaded again, even after it is moved or renamed, or its Document is deleted on the Instance; a file the Instance rejected is recorded too, so it is not uploaded again, and so is one the user cancelled or removed in the upload queue; a file whose content changed is uploaded as a new Document. Before uploading a file the record lacks, the app asks the Instance whether it holds it already; then the file is only recorded. A Watched Folder can be paused by the user, and stops syncing by itself when it is not reachable (until its access is granted again) or when the Account may no longer upload or its sign-in is rejected (until the user resumes it). The app syncs every Account's Watched Folders in the background about every 15 minutes, on unmetered networks unless the folder may use mobile data, and its files go through the Account's upload queue like any other; a file that failed to upload is tried again by each run. Optionally, every upload from a Watched Folder carries a tag named after the device (its device tag). In the Built-in Archive a Watched Folder may carry its own Library, which its files go to in place of the Account's upload Library; by default it follows the Account's. The app only reads the folder, never changes it. Deleted from the device on sign-out.
_Avoid_: Sync folder, hot folder, auto-upload folder

**Shortcut**:
An action offered on the app icon (a long-press on Android and iOS) that opens one workflow directly: scanning paper, searching Documents or the Archive Chat. Shortcuts follow the active Account's Capabilities and always wait behind the app lock.
_Avoid_: Quick action, app action, home screen action

**Widget**:
The quick actions widget on the home screen (Android and iOS) and, on iOS 16+, the Lock Screen: buttons that open one workflow directly, the same ones as the Shortcuts plus uploading a file. Like the Shortcuts it follows the active Account's Capabilities and waits behind the app lock; signed out it offers only opening the app. It shows nothing from the Instance and never talks to it.
_Avoid_: Home screen widget, app widget, quick actions (as the term)

**Recent Search**:
A search the user submitted earlier on this device, keyword or semantic, offered again to repeat it with one tap. Recent Searches belong to the active Account, never leave the device, and are deleted on sign-out.
_Avoid_: Saved search, search suggestion
In code, the Recent Searches of an Account are its search history (SearchHistoryStore, searchHistoryProvider).

**Custom Field**:
A user-defined, typed metadata field (text, number, amount, date, yes/no, link, choice or Document link) that the Instance keeps per Library in the Built-in Archive, or takes from Paperless-ngx in Companion Mode. The app shows a Document's Custom Fields and edits them in Edit details (Document link values stay read-only).
_Avoid_: Extra field, attribute, property

**Proxy Header**:
A request header the user enters for an Account, sent with every request to its Instance so a reverse proxy in front of the Instance (such as Authelia or Cloudflare Access) lets the app through. Stored with the API Key or API Token; the Instance itself never reads it.
_Avoid_: Custom header, extra header, proxy auth

**Client Certificate**:
A certificate with its private key (a PKCS#12 file and its password) that the user picks for an Account; the app presents it in every TLS handshake with its Instance, so a server in front of the Instance that requires mutual TLS lets the app through. Stored with the API Key or API Token; the Instance page shows only its subject and expiry.
_Avoid_: mTLS certificate, client cert, identity, device certificate

**API Key**:
A personal, revocable credential issued by a Paperless-AI Instance that authorises the app to act with a limited set of permissions. The app gets one from a sign-in, or the user creates one in the web UI and pastes it. The app revokes only keys it was issued (on sign-out, or when signing in again as the same user replaces the Account), never one the user pasted, which may be in use elsewhere.
_Avoid_: Token (that is the API Token of Paperless-ngx), password

**API Token**:
The Paperless-ngx counterpart of an API Key: the one personal token of a user on a Paperless-ngx Instance, obtained with username and password or pasted by the user. It carries all the permissions of that user and is shared with the user's other clients, so the app never revokes or rotates it.
_Avoid_: API Key (on Paperless-ngx), password, auth token
