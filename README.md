# Paperless-AI Mobile App

An **unofficial community client** for Paperless-AI on iOS and Android. It lets you browse, search, upload and chat with the documents held in your own self-hosted Paperless-AI Instance.

> This app is not made, endorsed or supported by the Paperless-AI project. Please report problems with the app here, not to the Paperless-AI maintainers.

## Status

Early development. The app connects to an Instance with an API Key (the key is kept in the Keychain or Keystore), detects what the Instance and the key allow (the Capabilities) and shows only the entry points those cover. The app is available in German and English (following the device language), with light, dark and system theme. You can browse the Documents (sorted, filtered and limited to one Library), search them by keyword or by meaning, and open one to read its file and details or hand it to another app; thumbnails and recently opened files are cached on the device (500 MB by default). In the Archive Chat you ask questions about the whole archive, optionally narrowed to a date range, a correspondent and a document type: the answer streams in, can be stopped, and lists the Sources it cites. From a Document you can also ask about just that Document. Archive Chats and Document Chats are kept on the device only, also across restarts, and are deleted when you disconnect; the list of past chats (from Home, the Archive Chat or a Document Chat) lets you continue or delete one or all of them. You can pick PDFs and images, several at once, or send them to the app from another app's share menu (on iOS once the Share Extension is set up, see `docs/ios-share-extension.md`), and upload them with an optional title, date, tags, correspondent, document type and target Library; each file shows its progress and result, and a failed file can be retried without creating a duplicate. In the Built-in Archive the app follows each new Document's Processing Status while it is open (backing off and stopping, with a way to check again, when the Instance keeps failing) and offers to open it once processed; in Companion Mode it says the file was sent and processing continues in the archive. You can also scan paper with the camera: the system scanner finds the page edges and corrects the perspective, you reorder, delete, retake or add pages, and the pages become one PDF on the device that opens in the upload form. The app explains the camera permission before the system asks and, when it is denied, leads to the system settings. Documents still processing are checked again on the next start. What has not been verified on a device yet, and what the app assumes about the Instance's upload answers, is listed in `docs/phase-d-known-limits.md`.

## Requirements

- iOS 15 or later, Android 8.0 (API 26) or later
- A Paperless-AI Instance running version 4.5.0 or later, reachable over HTTPS, and an API Key issued by it

## Development

Requires Flutter 3.50 (stable).

```sh
flutter pub get      # also generates the translations
flutter analyze
flutter test
flutter run
```

Project layout:

- `lib/app/` - root widget and router
- `lib/core/instance/` - the only code that talks to an Instance (HTTPS, API Key header, errors, cursor paging)
- `lib/core/connection/`, `lib/core/capabilities/` - connection state and Capability detection
- `lib/core/upload/` - files on their way to the upload form, the file picker and the share intake (device seams)
- `lib/core/scan/` - the document scanner and camera permission (device seams) and the assembly of scanned pages into one PDF
- `lib/core/theme/` - the single theme layer (design tokens, light/dark themes, theme mode); design rules in `docs/design.md`
- `lib/core/widgets/` - our own wrappers around UI components; features use these
- `lib/features/<feature>/` - one folder per feature
- `lib/l10n/` - translations (`app_en.arb`, `app_de.arb`); no user-visible text is hard-coded

Domain vocabulary is defined in [GLOSSARY.md](GLOSSARY.md), architecture decisions in [docs/adr/](docs/adr/).

## Licence

[MIT](LICENSE). The code is written from scratch; nothing is copied from GPL-licensed projects.
