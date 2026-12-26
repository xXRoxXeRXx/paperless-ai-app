<div align="center">

<img src="docs/assets/github_social_preview_1280x640.png" alt="Paperless-AI Mobile App" width="100%" />

# Paperless-AI Mobile App

**An unofficial community mobile client for [Paperless-AI](https://github.com/clusterzx/paperless-ai) and [Paperless-ngx](https://github.com/paperless-ngx/paperless-ngx) on Android and iOS.**  
Scan, search, organize, and chat with the documents in your self-hosted Paperless-AI archive, or connect straight to a Paperless-ngx server.

[![CI](https://github.com/xXRoxXeRXx/paperless-ai-app/actions/workflows/ci.yml/badge.svg)](https://github.com/xXRoxXeRXx/paperless-ai-app/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/xXRoxXeRXx/paperless-ai-app?label=Release)](https://github.com/xXRoxXeRXx/paperless-ai-app/releases)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
![Platforms](https://img.shields.io/badge/Platforms-Android%20%7C%20iOS-informational)
![Flutter](https://img.shields.io/badge/Flutter-3.50-02569B?logo=flutter&logoColor=white)

[Google Play Beta](#google-play-closed-beta) · [Screenshots](#screenshots) · [Features](#features) · [Requirements](#requirements) · [Paperless-ngx](#paperless-ngx) · [Installation](#installation) · [Development](#development)

</div>

> [!NOTE]
> This app is an independent community project and is not made, endorsed, or supported by the Paperless-AI or Paperless-ngx maintainers. Please report bugs and feature requests for the mobile app in this repository.

> [!IMPORTANT]
> **Help bring Paperless-AI to Google Play — Android Beta Testers Needed!**  
> Google Play requires at least **12 opted-in testers for 14 consecutive days** before the app can be released publicly. If you have an Android device and a Paperless-AI instance, please join the [Google Group](https://groups.google.com/g/paperless-ai-test) (`paperless-ai-test@googlegroups.com`) and install the closed beta from [Google Play](https://play.google.com/store/apps/details?id=io.github.xxroxxerxx.paperless_ai). See [Google Play Closed Beta](#google-play-closed-beta) below for step-by-step instructions.

## Screenshots

| Overview | Documents | Viewer | Archive Chat | Calendar |
| :---: | :---: | :---: | :---: | :---: |
| <img src="docs/assets/dashboard.png" alt="Overview screen" width="165" /> | <img src="docs/assets/documents.png" alt="Documents screen" width="165" /> | <img src="docs/assets/document_viewer.png" alt="Document viewer screen" width="165" /> | <img src="docs/assets/chat.png" alt="Archive Chat screen" width="165" /> | <img src="docs/assets/calendar.png" alt="Calendar screen" width="165" /> |

## Features

- **Overview & Offline Quick Access**: At-a-glance archive stats (total, added in 7 days, due in 7 days), upcoming deadlines, recent documents, and **Pinned Documents** stored offline per Account. Adapts to a two-column layout on tablets and landscape screens.
- **Browse, Search & PDF Viewer**: Filter, sort, and scope Documents to a Library; run keyword or semantic search with local recent-search history; read PDFs with in-document text search and match navigation; inspect formatted Custom Fields; edit single or bulk Document metadata; turn, remove, reorder and split the pages of a PDF into several Documents (Paperless-AI 4.8.2+ Built-in Archive, Paperless-ngx 2.18+); merge selected PDFs into one (Paperless-AI 4.8.2+ Built-in Archive, Paperless-ngx); download multiple Documents as a `.zip` archive (Paperless-AI 4.8.1+); manage Tags, Correspondents, Document Types, Notes (4.8.1+), and Trash.
- **Archive Chat & Document Chat**: Stream AI answers across your entire archive (optionally filtered by date range, correspondent, and document type) or chat about a single Document. Clickable cited Sources jump directly to the cited PDF page and highlight the passage. Chat history stays local on the device and is cleared on sign-out.
- **Calendar & Reminders**: View appointments, due dates, and deadlines extracted from your documents; enable local Reminders (1, 3, or 7 days in advance — privacy-safe when app lock is active) and export any date to your device calendar via `.ics` share.
- **Share Links**: Create, copy, share, and revoke time-limited or permanent public links to archived PDFs or original files — directly on a Document (Paperless-AI 4.8.1+) or across all writable Libraries in the app-wide *Share links* overview (4.9.0+).
- **Camera Scanner, Uploads & Share Intake**: Scan paper documents with the native system scanner (ML Kit on Android, VisionKit on iOS) with edge detection, perspective correction, and page reordering; upload several files at once via a persistent queue with foreground Processing Status tracking — PDFs, images, Office and OpenDocument files, text and CSV, HTML, and e-mails (`.eml`), as far as the Instance takes them (Office files need the Office converter on Paperless-AI or Tika on Paperless-ngx); share files directly from other apps, or on Android pick the app in "Open with" for a file.
- **In Every App's File Picker (Android)**: Attach Documents from your archive in any app, save files into it, and rename, delete or change Documents there; one location per Account, behind the app lock when it is on.
- **Multi-Account & Security**: Switch between multiple Accounts or Instances from the avatar; HTTPS sign-in (plain HTTP only to local addresses, on request) with two-factor authentication and personal API Key storage in the platform Keychain / Keystore (passwords are never saved); automatic Capability detection; optional biometric app lock with `FLAG_SECURE` screen protection.
- **Native Polish**: Material 3 Expressive Light, Dark, and System themes, translations in ten languages (English, German, French, Spanish, Italian, Dutch, Polish, Portuguese (Brazil), Simplified Chinese, and Japanese) with per-app language support on Android 13+ and iOS, long-press App Shortcuts (*Scan paper*, *Search Documents*, *Archive Chat*), and a quick actions Widget for the home screen (Android and iOS) and the iOS Lock Screen.

## Requirements

- **Android** 8.0 (API 26) or later, or **iOS** 15.0 or later
- A self-hosted **Paperless-AI Instance** running **v4.8.0 or later** (in either **Built-in Archive** or **Companion Mode**), reachable over **HTTPS** (or plain HTTP in your home network or VPN, see Advanced sign-in options), with first-time setup completed and a user account (password, single sign-on on 4.10 or later, or a pasted API Key)  
  *(Optional features such as Document Notes, ZIP downloads, and Share Links automatically unlock on Paperless-AI **4.8.1+** and **4.9.0+**.)*
- **or** a self-hosted **Paperless-ngx Instance** running **v2.16.0 or later** (2.x or 3.x), reachable over **HTTPS** (or plain HTTP in your home network or VPN), with a user account (password, with a two-factor code if enabled, single sign-on on 3.0 or later, or an API Token). The app speaks Paperless-ngx API version 9 or 10, whichever the Instance offers.

### Single sign-on on Paperless-AI

On Paperless-AI 4.10 or later, the sign-in step offers the Instance's single sign-on button when apps may use it. The sign-in opens in the system browser, you confirm the app there, and the app gets a personal API Key named after the device (*App: <device>*), revocable under *Settings → API keys*. Nothing changes at the identity provider. An admin allows the app once under *Settings → Sign-in → Apps that may sign in with single sign-on* (`OIDC_APP_REDIRECT_URIS`) with the address **`io.github.xxroxxerxx.paperlessai:/oauth/callback`**. When the browser is closed without an answer, the app shows this address with a copy button.

### Archive Modes

The app supports both **Built-in Archive** and **Companion Mode** (Paperless-AI 4.8+ running on top of Paperless-ngx) and adapts automatically from the Instance's Capabilities. All traffic goes exclusively through Paperless-AI's `/api/*` endpoints.

| Area | Built-in Archive | Companion Mode |
| --- | --- | --- |
| **Libraries** | Supported (scoping, upload target selection, per-Library access) | Not applicable; Library controls are hidden |
| **Uploads** | Persistent queue with foreground Processing Status tracking across restarts | Forwarded to Paperless-ngx without Processing Status tracking |
| **Document editing & metadata** | Edit details, bulk edits, Edit pages (4.8.2+, with Undo), Tags / Correspondents / Document Types | Edit details & bulk edits where supported by Capabilities; Custom Fields are read-only in both modes |
| **Notes, Share Links & Trash** | Supported (Notes & Share Links on 4.8.1+, Share Links overview on 4.9.0+, Trash restore/delete) | Hidden when not advertised by Instance Capabilities |
| **Filter counts** | Exact counts | May be approximate on large archives (shown with `~`) |

### Paperless-ngx

The app also connects directly to a Paperless-ngx server, without Paperless-AI in between. It recognises which of the two an address runs, and an Account of each kind can be used side by side. All traffic goes only to the Paperless-ngx `/api/*` endpoints of the Account's Instance. What the user may do follows their permissions in Paperless-ngx.

| Area | On Paperless-ngx |
| --- | --- |
| **Sign-in** | Password (with two-factor code), single sign-on with the Instance's OpenID Connect providers (3.0 or later, see below), or API Token; Instances older than 2.16.0 and reverse-proxy login pages are refused with a clear message |
| **Documents** | Browse, keyword search, filter and sort with exact filter counts; PDF viewer with in-document search; thumbnails; Pinned Documents |
| **Editing** | Edit details, bulk edits, Edit pages (2.18+; on 2.x it replaces the original), delete; manage Tags, Correspondents and Document Types; Custom Fields are shown read-only |
| **Notes, Share Links & Trash** | Supported, including the app-wide *Share links* overview; Trash restore and delete |
| **ZIP download** | Supported, without a limit on the number of Documents |
| **Uploads** | File picker, scanner and share intake through the persistent queue, with Processing Status tracking |
| **With AI switched on (3.x)** | Archive Chat and Document Chat; each question stands alone, without filters |
| **Not available** | Semantic search, Calendar and Libraries (these need Paperless-AI); their tabs and entries are hidden |

#### Single sign-on on Paperless-ngx

On Paperless-ngx 3.0 or later, the sign-in step offers a *Sign in with …* button for every OpenID Connect provider set up in Paperless-ngx (`PAPERLESS_SOCIALACCOUNT_PROVIDERS`). The sign-in opens in the system browser, never inside the app; afterwards Paperless-ngx hands the app the user's API Token. The app signs in at the provider as the client Paperless-ngx uses, so an admin sets up that client once at the identity provider:

- make it a **public client with PKCE** (no client secret), because an app cannot keep a secret, and
- allow the redirect URI **`io.github.xxroxxerxx.paperlessai:/oauth/callback`**.

A confidential client (client authentication on), as in the Keycloak example of the Paperless-ngx docs, does not work as is. Until the client is set up, users sign in with an API Token.

## Installation

### Google Play Closed Beta

We need your help to unlock public Google Play access! Google requires a closed test with at least **12 active testers over 14 consecutive days** before allowing a production release.

How to join:
1. **Join the tester Google Group** using the same Google account you use in the Google Play Store:  
   [groups.google.com/g/paperless-ai-test](https://groups.google.com/g/paperless-ai-test) (`paperless-ai-test@googlegroups.com`)
2. **Opt in and install the app from Google Play:**
   - **Android / Play Store:** [Paperless-AI on Google Play](https://play.google.com/store/apps/details?id=io.github.xxroxxerxx.paperless_ai)
   - **Web opt-in link:** [Join the closed test on the web](https://play.google.com/apps/testing/io.github.xxroxxerxx.paperless_ai)
3. **Keep the app installed for at least 14 days** and open/use it occasionally with your self-hosted Paperless-AI instance (`v4.8.0+` over HTTPS).
4. **Share feedback:** Found a bug, crash, or rough edge? Please open an issue on [GitHub Issues](https://github.com/xXRoxXeRXx/paperless-ai-app/issues) — real tester feedback directly helps get the production release approved.

### Direct APK (GitHub Releases)

Pre-built signed Android APKs (with SHA-256 checksums, CycloneDX SBOM, and SLSA build provenance attestation) are published on the [GitHub Releases](https://github.com/xXRoxXeRXx/paperless-ai-app/releases) page for each tagged release. For iOS or custom builds, see **Development** below.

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

The iOS Share Extension target and entitlements are wired in the Xcode project; build and signing details for macOS are documented in [docs/ios-share-extension.md](docs/ios-share-extension.md).

### iOS Widget extension

The Widget is a second extension target, `QuickActionsWidget` (bundle id `io.github.xxroxxerxx.paperlessAi.QuickActionsWidget`), in the same App Group `group.io.github.xxroxxerxx.paperlessAi` as the app and the Share Extension. With manual signing it needs its own App ID with the App Groups capability and its own provisioning profile. See [docs/ios-widget-extension.md](docs/ios-widget-extension.md).

## Project Layout

- `lib/app/` — Root widget, router, shortcuts, and bundled licence registry
- `lib/core/instance/` — Single layer talking to a Paperless-AI Instance (HTTPS, API Key header, errors, cursor paging)
- `lib/core/connection/`, `lib/core/capabilities/` — Multi-account connection state and Capability detection
- `lib/core/upload/` — Persistent upload queue, file picker, and share-intent seams
- `lib/core/scan/` — Native document scanner seam (ML Kit / VisionKit) and camera permissions
- `lib/core/theme/` — Design tokens, Material 3 Expressive light/dark themes ([docs/design.md](docs/design.md))
- `lib/core/widgets/` — Shared UI wrappers used across features
- `lib/features/<feature>/` — Feature modules (connection, dashboard, documents, chat, calendar, upload, settings)
- `lib/l10n/` — ARB translations for all ten supported languages (see [docs/translations.md](docs/translations.md))

## Documentation & Community

- Full project documentation (architecture, API, data, testing, release): [docs/project-documentation.md](docs/project-documentation.md)
- Domain vocabulary: [GLOSSARY.md](GLOSSARY.md)
- Architecture Decision Records: [docs/adr/](docs/adr/)
- Design guidelines: [docs/design.md](docs/design.md)
- Translations & terminology table: [docs/translations.md](docs/translations.md)
- Contributing: [CONTRIBUTING.md](CONTRIBUTING.md)
- Privacy policy: [PRIVACY.md](PRIVACY.md)
- Security policy: [SECURITY.md](SECURITY.md)
- Changelog: [CHANGELOG.md](CHANGELOG.md)

## License

[MIT](LICENSE). Written from scratch; no code is copied from GPL-licensed projects.

Bundled third-party assets carry their own licenses in the repository and in-app license screen:
- Roboto & Roboto Mono fonts (`assets/fonts/`): SIL Open Font License 1.1 ([assets/fonts/OFL.txt](assets/fonts/OFL.txt))
