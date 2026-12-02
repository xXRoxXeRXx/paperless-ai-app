# Paperless-AI Mobile App

[![CI](https://github.com/xXRoxXeRXx/paperless-ai-app/actions/workflows/ci.yml/badge.svg)](https://github.com/xXRoxXeRXx/paperless-ai-app/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
![Platforms](https://img.shields.io/badge/Platforms-Android%20%7C%20iOS-informational)
![Flutter](https://img.shields.io/badge/Flutter-3.50-02569B?logo=flutter&logoColor=white)

An **unofficial community mobile client** for [Paperless-AI](https://github.com/clusterzx/paperless-ai) on Android and iOS. Browse, search, scan, upload, and chat with the documents in your own self-hosted Paperless-AI Instance.

> [!NOTE]
> This app is an independent community project and is not made, endorsed, or supported by the Paperless-AI maintainers. Please report bugs and feature requests for the mobile app in this repository.

## Screenshots

| Overview | Documents | Archive Chat | Calendar |
| :---: | :---: | :---: | :---: |
| <img src="docs/assets/dashboard.png" alt="Overview screen" width="200" /> | <img src="docs/assets/documents.png" alt="Documents screen" width="200" /> | <img src="docs/assets/chat.png" alt="Archive Chat screen" width="200" /> | <img src="docs/assets/calendar.png" alt="Calendar screen" width="200" /> |

## Features

- **Secure Connection & Capabilities**: Signs in over HTTPS with your Paperless-AI username and password (including two-factor authentication); the Instance issues a personal API Key that is stored in the platform Keychain / Keystore, while the password is never saved. Automatically detects the Instance's Capabilities, and only shows features supported by your server and key. Optional biometric app lock.
- **Browse & Search Documents**: Filter, sort, and scope Documents to a Library; run keyword or semantic search; view PDFs and metadata, including the read-only Custom Fields of a Document; share or open files in other apps; local cache for thumbnails and recently opened files (up to 500 MB, least recently used entries removed first).
- **Archive Chat & Document Chat**: Stream answers across your whole archive (optionally filtered by date range, correspondent, and document type) or ask questions about a single Document, with clickable cited Sources and local-only chat history (automatically cleared on disconnect).
- **Upload & Share Intake**: Upload multiple PDFs or images with optional title, date, tags, correspondent, document type, and target Library; share files directly from other apps into Paperless-AI; per-file progress, idempotent retries, and foreground Processing Status tracking.
- **Camera Document Scanner**: Scan paper documents with the system scanner (ML Kit on Android, VisionKit on iOS), which handles edge detection, perspective correction, and reviewing, reordering, retaking and deleting pages, and hands back a single PDF ready for upload.
- **Themes & Localization**: Native Material 3 design with Light, Dark, and System themes, plus English and German translations following the device language.

## Requirements

- **Android** 8.0 (API 26) or later, or **iOS** 15.0 or later
- A self-hosted **Paperless-AI Instance** running **v4.8.0 or later** (in either **Built-in Archive** or **Companion Mode**), reachable over **HTTPS**, with first-time setup completed and a user account that may sign in with a password

### Archive Modes

The app supports both **Built-in Archive** and **Companion Mode** (Paperless-AI 4.8+ running on top of Paperless-ngx) and adapts automatically from the Instance's Capabilities. All traffic goes exclusively through Paperless-AI's `/api/*` endpoints.

| Area | Built-in Archive | Companion Mode |
| --- | --- | --- |
| **Libraries** | Supported (scoping, upload target selection, per-Library access) | Not applicable; Library controls are hidden |
| **Uploads** | Foreground Processing Status tracking and resumption across restarts | Forwarded to Paperless-ngx without Processing Status tracking |
| **Filter counts** | Exact counts | May be approximate on large archives (shown with `~`) |
| **Paperless-ngx-only features** | — | Out of scope (Storage Paths, Workflows, metadata editing); Custom Fields are shown read-only in both modes |

## Installation

Pre-built Android APKs (with SHA-256 checksums) are published on the [GitHub Releases](https://github.com/xXRoxXeRXx/paperless-ai-app/releases) page once tagged. For iOS or custom builds, see **Development** below.

## Development

Requires **Flutter 3.50** (stable) and Dart `^3.14.0`.

```sh
flutter pub get      # installs packages and generates l10n files
flutter analyze
flutter test
flutter run
```

### Android Release Signing

Local `flutter build apk --release` falls back to the debug key when no keystore is configured. To sign a release build locally, create `android/key.properties` (git-ignored):

```properties
storePassword=<keystore-password>
keyPassword=<key-password>
keyAlias=<key-alias>
storeFile=<path-relative-to-android-dir.jks>
```

Automated GitHub Releases (`.github/workflows/release.yml` on `v*` tags) require four repository secrets: `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, and `ANDROID_KEY_PASSWORD`.

### iOS Share Extension

The iOS Share Extension source files are included in the repository; adding the extension target in Xcode on macOS is documented in [docs/ios-share-extension.md](docs/ios-share-extension.md).

## Project Layout

- `lib/app/` — Root widget, router, and bundled licence registry
- `lib/core/instance/` — The single layer that talks to a Paperless-AI Instance (HTTPS, API Key header, errors, cursor paging)
- `lib/core/connection/`, `lib/core/capabilities/` — Connection state and Capability detection
- `lib/core/upload/` — Upload queue intake, file picker, and share-intent seams
- `lib/core/scan/` — Document scanner (system scanner seam) and camera permission seams
- `lib/core/theme/` — Design tokens, Material 3 light/dark themes, and theme mode ([docs/design.md](docs/design.md))
- `lib/core/widgets/` — Shared UI wrappers used across features
- `lib/features/<feature>/` — Feature modules (connection, dashboard, documents, chat, upload, settings)
- `lib/l10n/` — English and German ARB translations (`app_en.arb`, `app_de.arb`)

## Documentation & Community

- Full project documentation (architecture, API, data, testing, release): [docs/project-documentation.md](docs/project-documentation.md)
- Domain vocabulary: [GLOSSARY.md](GLOSSARY.md)
- Architecture Decision Records: [docs/adr/](docs/adr/)
- Design guidelines: [docs/design.md](docs/design.md)
- Contributing: [CONTRIBUTING.md](CONTRIBUTING.md)
- Security policy: [SECURITY.md](SECURITY.md)
- Changelog: [CHANGELOG.md](CHANGELOG.md)

## License

[MIT](LICENSE). Written from scratch; no code is copied from GPL-licensed projects.

Bundled third-party assets carry their own licenses in the repository and in-app license screen:
- Paperless-AI logo (`assets/brand/logo.png`): MIT License ([assets/brand/LICENSE](assets/brand/LICENSE))
- Roboto & Roboto Mono fonts (`assets/fonts/`): SIL Open Font License 1.1 ([assets/fonts/OFL.txt](assets/fonts/OFL.txt))
