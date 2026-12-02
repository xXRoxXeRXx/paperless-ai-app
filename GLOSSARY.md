# Paperless-AI Mobile App

A community mobile client (iOS and Android) for Paperless-AI. It lets people browse, search, upload and chat with the documents held in their own Paperless-AI archive.

## Language

**Instance**:
One self-hosted Paperless-AI server that the app connects to, identified by its URL.
_Avoid_: Server, backend, host

**Built-in Archive**:
The Paperless-AI operating mode in which the Instance stores the documents itself.
_Avoid_: Native mode, standalone mode

**Companion Mode**:
The Paperless-AI operating mode in which the documents live in a separate Paperless-ngx system and the Instance acts on top of it.
_Avoid_: ngx mode, sidecar mode

**Document**:
A single archived file together with its extracted text and metadata, held by the Instance.
_Avoid_: File, scan, item

**Library**:
A named collection of Documents inside the Built-in Archive. Access to Documents is granted per Library. Companion Mode has no Libraries.
_Avoid_: Folder, collection, workspace

**Archive Chat**:
A conversation in which the user asks questions across all Documents they may read and receives an answer grounded in cited Sources.
_Avoid_: Global chat, search chat

**Document Chat**:
A conversation about one single Document.
_Avoid_: Single chat, file chat

**Source**:
A Document cited in a chat answer as evidence, shown with the passage it was drawn from.
_Avoid_: Reference, citation, hit

**Capabilities**:
What a given Instance allows the app to do, derived from its archive mode and the permissions of the API Key in use. The app hides functions the Capabilities do not cover.
_Avoid_: Features, permissions, feature flags

**Calendar**:
The appointments, due dates and deadlines the Instance found in Documents, each tied to the Document it comes from. Available only when the Instance has date recognition switched on.
_Avoid_: Events, agenda (a Reminder is a notification about a Calendar date, not the Calendar)
In code, one entry is a CalendarEvent (and CalendarEventItem, UpcomingEvents), mirroring the events field of the Instance's calendar API. That is an accepted internal name; UI copy and prose still say Calendar, never Events.

**Reminder**:
A notification on this device that comes a chosen number of days before a date in the Calendar of the active Account and opens its Document when tapped. Reminders are scheduled by the app itself, never by the Instance; with the app lock on they do not say what the date is.
_Avoid_: Alert, push notification, deadline notification

**Share Link**:
A secret, public URL through which people without an account may open one Document of the Built-in Archive, until it expires or is revoked.
_Avoid_: Public link, share URL

**Processing Status**:
Whether an uploaded Document is still pending, processed, failed or skipped on the Instance.
_Avoid_: Upload state, OCR state

**Account**:
One sign-in of the app: an Instance together with the API Key of one user there. The app can keep several Accounts on the device and works with one, the active Account, at a time; each keeps its own local data.
_Avoid_: Profile, login, connection

**Shortcut**:
An action offered on the app icon (a long-press on Android and iOS) that opens one workflow directly: scanning paper, searching Documents or the Archive Chat. Shortcuts follow the active Account's Capabilities and always wait behind the app lock.
_Avoid_: Quick action, app action, home screen action

**Recent Search**:
A search the user submitted earlier on this device, keyword or semantic, offered again to repeat it with one tap. Recent Searches belong to the active Account, never leave the device, and are deleted on sign-out.
_Avoid_: Saved search, search suggestion
In code, the Recent Searches of an Account are its search history (SearchHistoryStore, searchHistoryProvider).

**Custom Field**:
A user-defined, typed metadata field (text, number, amount, date, yes/no, link, choice or Document link) that the Instance keeps per Library in the Built-in Archive, or takes from Paperless-ngx in Companion Mode. The app shows a Document's Custom Fields read-only.
_Avoid_: Extra field, attribute, property

**API Key**:
A personal, revocable credential issued by an Instance that authorises the app to act with a limited set of permissions.
_Avoid_: Token, password
