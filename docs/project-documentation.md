# Project Documentation

A complete technical description of the Paperless-AI Mobile App: what it does, how it is built, how data flows through it, and how to work on it. It complements the shorter, focused documents next to it:

| Document | Covers |
|---|---|
| [README.md](../README.md) | Features, requirements, quick start |
| [GLOSSARY.md](../GLOSSARY.md) | Domain vocabulary (use these terms everywhere) |
| [docs/adr/](adr/) | Architecture Decision Records |
| [docs/design.md](design.md) | UI rules: Material 3 tokens, components, patterns |
| [docs/ios-share-extension.md](ios-share-extension.md) | One-time Xcode setup for the iOS Share Extension |
| [docs/ios-files-extension.md](ios-files-extension.md) | The iOS Files app extension: signing and what to check on a device |
| [docs/ios-widget-extension.md](ios-widget-extension.md) | The iOS Widget extension target and what to check on a Mac |
| [CONTRIBUTING.md](../CONTRIBUTING.md) | Contribution workflow and conventions |
| [SECURITY.md](../SECURITY.md) | Vulnerability reporting and security notes |

Capitalized domain terms (Instance, Document, Library, Capabilities, …) are used exactly as defined in the glossary.

## Contents

1. [Purpose and scope](#1-purpose-and-scope)
2. [Technology stack](#2-technology-stack)
3. [Repository layout](#3-repository-layout)
4. [Architecture](#4-architecture)
5. [App start and routing](#5-app-start-and-routing)
6. [Connection and authentication](#6-connection-and-authentication)
7. [The Instance client](#7-the-instance-client)
8. [Capabilities](#8-capabilities)
9. [Paperless-AI API reference](#9-paperless-ai-api-reference)
10. [Features](#10-features)
11. [Data kept on the device](#11-data-kept-on-the-device)
12. [Security and privacy](#12-security-and-privacy)
13. [Localization](#13-localization)
14. [Theme and design system](#14-theme-and-design-system)
15. [Testing](#15-testing)
16. [Build, CI and release](#16-build-ci-and-release)
17. [Platform specifics](#17-platform-specifics)
18. [Working on the code](#18-working-on-the-code)

---

## 1. Purpose and scope

The app is an unofficial community client for [Paperless-AI](https://github.com/clusterzx/paperless-ai) on Android and iOS. It connects to exactly one self-hosted **Instance** at a time and lets the user:

- browse, filter, search (keyword and semantic) and view **Documents**,
- ask questions across the whole archive (**Archive Chat**) or about one Document (**Document Chat**), with cited **Sources**,
- upload PDFs and images (picker, share sheet, camera scanner) and follow their **Processing Status**,
- see dates found in Documents (**Calendar**),
- protect the app with the device's biometrics / screen lock.

**Paperless-ngx:** the app talks only to the active Account's Instance, through the Paperless-AI API or, for a Paperless-ngx Instance, the Paperless-ngx API ([ADR 0003](adr/0003-talk-to-paperless-ai-or-paperless-ngx-api.md), superseding ADR 0001). In **Companion Mode** the Paperless-AI Instance forwards to Paperless-ngx behind its own endpoints, unchanged. Direct Paperless-ngx support is being built in phases (spec #134).

**Server requirements:** Paperless-AI **4.8.0 or newer** (`minimumInstanceVersion` in `lib/core/instance/instance_version.dart`; native app sign-in via `POST /api/auth/token` first appears there), reachable over **HTTPS**, with first-time setup completed.

**Device requirements:** Android 8.0 (API 26, `minSdk = 26`) or iOS 15.0.

---

## 2. Technology stack

| Area | Choice | Notes |
|---|---|---|
| Framework | Flutter 3.50 (stable), Dart `^3.14.0` | CI pins `3.50.1` |
| UI widgets | `material_ui`, `cupertino_ui` | The unbundled Material/Cupertino packages, not the SDK-internal ones |
| State management | `flutter_riverpod` 3 | `Provider`, `Notifier`, `AsyncNotifier`; no code generation |
| Routing | `go_router` 18 | One router, `StatefulShellRoute` for tabs |
| HTTP | `dio` 5 | Used only in `lib/core/instance/`, under `InstanceTransport` |
| Secure storage | `flutter_secure_storage` | Keychain (iOS) / Keystore-backed (Android) |
| Preferences | `shared_preferences` (`SharedPreferencesAsync`) | Settings, install marker, pending uploads |
| PDF rendering | `pdfrx` | In-app PDF viewer |
| Markdown | `flutter_markdown_plus`, `markdown` | Chat answers |
| Scanner | `flutter_doc_scanner` | ML Kit (Android), VisionKit (iOS) |
| Files in/out | `file_picker`, `receive_sharing_intent`, `share_plus`, `open_filex` | `receive_sharing_intent` serves the iOS Share Extension only; Android share and "Open with" intents go through `SharedFileIntake` in MainActivity |
| App icon Shortcuts | `quick_actions` | |
| Widget | none (own channel `paperless_ai/home_widget`) | Android: Jetpack Glance in `android/app` (`QuickActionsWidget.kt`, `HomeWidgetChannel.kt`); iOS: WidgetKit extension `ios/QuickActionsWidget` and `HomeWidgetLaunch.swift` |
| Device auth | `local_auth` (+ `_android`, `_darwin`) | App lock |
| Colour | `dynamic_color` | Android 12+ wallpaper seed |
| Misc | `device_info_plus`, `package_info_plus`, `path_provider`, `url_launcher`, `intl` | |
| Store review | `in_app_review` | Google Play In-App Review, StoreKit |
| Lints | `flutter_lints` 6 | `analysis_options.yaml` |

Fonts (Roboto, Roboto Mono) and the app's own logo (source: `docs/assets/logo.svg`) are bundled under `assets/`; the font licences are registered with Flutter's licence registry in `lib/app/bundled_licences.dart`.

---

## 3. Repository layout

```
lib/
├── main.dart                  Entry point: error hooks → log file, ProviderScope
├── app/                       Root widget, router, messenger, bundled licences
├── core/                      Cross-feature building blocks (no screens)
│   ├── instance/              THE network layer: InstanceTransport, the two Instance clients, sign-in, errors, URL, paging, session
│   ├── connection/            ConnectionController, instanceClientProvider, instanceSignInProvider
│   ├── capabilities/          Capability detection and derivation
│   ├── credentials/           Credentials model + secure store
│   ├── cache/                 Disk LRU cache for thumbnails and files
│   ├── chat_history/          On-device store for past chats
│   ├── upload/                UploadFile, picker, share intake, pending-upload store
│   ├── scan/                  Document scanner + camera permission seams
│   ├── lock/                  App lock settings, device authenticator, app-switcher privacy
│   ├── logging/               Local diagnostic log (JSONL ring buffer)
│   ├── preferences/           PreferenceStore + EnumPreference helper
│   ├── theme/                 Tokens, light/dark theme, accent, theme mode
│   ├── widgets/               App* wrappers around Material components
│   └── app_info, clock, format, install, links, share, store_review, unset.dart
├── features/<feature>/
│   ├── data/                  Repositories and models (talk to InstanceClient)
│   └── presentation/          Screens, widgets, controllers (Riverpod notifiers)
└── l10n/                      ARB files of the ten languages (+ generated/, git-ignored)

test/                          Mirrors lib/; test/support/ holds fakes and helpers
android/, ios/                 Platform projects (method channels, manifest, Share Extension)
assets/brand, assets/fonts     Bundled logo, and fonts with their licence
docs/                          This documentation, ADRs, design rules
.github/                       CI and release workflows, issue templates
```

Features: `accounts`, `app_lock`, `calendar`, `chat`, `connect`, `connection` (Instance info screen), `documents`, `home` (Overview), `metadata` (tags, correspondents, document types), `scan`, `settings`, `shell` (tab scaffold), `shortcuts` (Shortcuts and the Widget), `start`, `store_review` (when to ask for a review), `trash`, `upload`, `watched_folders` (Android; also has a `background/` folder for the background run).

---

## 4. Architecture

### 4.1 Layers

```mermaid
flowchart TD
    UI["Screens & widgets<br/>features/*/presentation"] --> CTRL["Controllers<br/>Notifier / AsyncNotifier"]
    CTRL --> REPO["Repositories<br/>features/*/data"]
    CTRL --> CAPS["capabilitiesProvider"]
    REPO --> CLIENT["instanceClientProvider<br/>InstanceClient"]
    CAPS --> CLIENT
    CLIENT -->|"HTTPS + x-api-key"| INSTANCE[("Paperless-AI Instance")]
    REPO --> CACHE["AppCache"]
    CTRL --> STORES["Device stores<br/>chat history, preferences,<br/>pending uploads, logs"]
    CONN["ConnectionController"] --> CREDS["CredentialStore"]
    CONN -.builds.-> CLIENT
```

Rules that hold across the codebase:

1. **Only `lib/core/instance/` talks to the network.** Feature code obtains the client via `instanceClientProvider` (directly or through a repository provider) and never imports `dio`.
2. **Repositories are null while disconnected.** Every `xxxRepositoryProvider` returns `null` without a connection and is rebuilt when the connection changes, so no request can leak to a previous Instance.
3. **Features decide from `Capabilities`, never from archive mode or scopes directly** (see [§8](#8-capabilities)).
4. **Every device dependency is a seam**: an `abstract interface class` plus a `Provider` holding the real implementation. Tests override the provider with a fake (see [§15](#15-testing)).
5. **UI uses the `App*` wrappers** in `lib/core/widgets/`, never Material widgets directly ([design.md](design.md)).
6. **No hard-coded user-visible strings**; everything comes from `AppLocalizations`.

### 4.2 Riverpod conventions

- Global providers are top-level `final` variables next to the class they expose.
- Long-lived, connection-scoped state (upload queue, Archive Chat) lives in `Notifier`s that `ref.watch` a repository provider; a new connection therefore resets them automatically.
- `AsyncNotifierProvider(retry: (_, _) => null)` is used where failures are shown with an explicit "check again" action instead of automatic retries (Capabilities).
- Sequential writes to device stores are serialized with a simple future queue (`_serial` / `_serially`) so concurrent operations never interleave (cache, log store, chat history).

### 4.3 Seams at a glance

| Seam (interface) | Real implementation | Provider |
|---|---|---|
| HTTP adapter (`InstanceHttpAdapterFactory`, one adapter per client) | `instanceHttpAdapters` | `instanceHttpAdapterFactoryProvider` |
| `CredentialStore` | `SecureCredentialStore` | `credentialStoreProvider` |
| `AppCache` | `DiskAppCache` | `appCacheProvider` |
| `ChatHistoryStore` | `FileChatHistoryStore` | `chatHistoryStoreProvider` |
| `PreferenceStore` | `SharedPreferenceStore` | `preferenceStoreProvider` |
| `AppLogStore` | `FileAppLogStore` | `appLogStoreProvider` |
| `StoreReview` | `DeviceStoreReview` | `storeReviewProvider` |
| `DocumentPicker` | `DeviceDocumentPicker` | `documentPickerProvider` |
| `ShareIntake` | `DeviceShareIntake` | `shareIntakeProvider` |
| `DocumentScanner` | `DeviceDocumentScanner` | `documentScannerProvider` |
| `CameraPermission` | `DeviceCameraPermission` | `cameraPermissionProvider` |
| `DeviceAuthenticator` | `LocalAuthDeviceAuthenticator` | `deviceAuthenticatorProvider` |
| `AppSwitcherPrivacy` | `DeviceAppSwitcherPrivacy` | `appSwitcherPrivacyProvider` |
| `AppShortcuts` | `DeviceAppShortcuts` | `appShortcutsProvider` |
| `HomeWidget` | `DeviceHomeWidget` | `homeWidgetProvider` |
| Clock | `DateTime.now` | `nowProvider` |

Further seams exist for link opening and sharing (`core/links`, `core/share`) and device name (`core/app_info`).

---

## 5. App start and routing

### 5.1 Start sequence

1. `main()` registers bundled licences, creates the `FileAppLogStore`, and hooks `FlutterError.onError` and `PlatformDispatcher.onError` so uncaught errors land in the local log.
2. `ProviderScope` wraps `PaperlessAiApp` (`lib/app/app.dart`), which wires theme (accent + dynamic seed), theme mode, localization delegates, the router, and the `AppLockGate`. It also watches `sharedFilesInboxProvider` so share-sheet files are received for the whole app lifetime.
3. The router starts on `/loading` while `ConnectionController.build()` runs:
   - On the **first launch after an install** (`InstallMarker` missing) it wipes leftover credentials, cache, chat history, Recent Searches and logs. The iOS Keychain survives uninstall; this prevents a reinstall from silently reconnecting.
   - It reads stored credentials and becomes `Connected` (without a network call) or `Disconnected`.
4. `capabilitiesProvider` then detects Capabilities in the background (see [§8](#8-capabilities)).

### 5.2 Routes

Defined once in `AppRoutes` (`lib/app/router.dart`); features never hard-code paths.

| Path | Screen | Access |
|---|---|---|
| `/loading` | Spinner | While credentials are read |
| `/` | `StartScreen` | Disconnected only |
| `/connect` | `ConnectScreen` | Disconnected only |
| `/settings`, `/settings/logs` | `SettingsScreen`, `AppLogsScreen` | Always |
| `/home` | `HomeScreen` (Overview) — tab 1 | Connected |
| `/home/instance` | `InstanceScreen` | Connected |
| `/home/accounts`, `/home/accounts/add` | `AccountsScreen`, `ConnectScreen` (adding an Account) | Connected |
| `/home/chats` | `ChatHistoryScreen` | Connected |
| `/home/saved-archive-chat` | `ArchiveChatScreen` (a saved chat where there is no Chat tab) | Connected |
| `/home/upload` | `UploadScreen` (open via `uploadEntryProvider`) | Connected |
| `/home/documents` | `DocumentsScreen` — tab 2 | Connected |
| `/home/documents/:id` | `DocumentDetailScreen` | Connected; malformed id → list |
| `/home/documents/:id/chat` | `DocumentChatScreen` | Connected |
| `/home/documents/:id/pages` | `DocumentPagesEditorScreen` (Edit pages) | Connected |
| `/home/chat` | `ArchiveChatScreen` — tab 3 (on Paperless-ngx only with AI on) | Connected |
| `/home/share-links-tab` | `ShareLinksOverviewScreen` — last tab | Connected |
| `/home/share-links` | `ShareLinksOverviewScreen` on a page of its own | Connected |
| `/home/calendar` | `CalendarScreen` (navigation menu and Overview; Paperless-AI) | Connected |
| `/home/metadata` | `MetadataScreen` (navigation menu) | Connected |
| `/home/trash` | `TrashScreen` (navigation menu) | Connected |

The tabs (Overview, Documents, Chat, Share links) are branches of a `StatefulShellRoute.indexedStack` rendered by `AppShell` with a bottom `AppNavigationBar`; each tab keeps its own stack and scroll position, and tapping the active tab returns to its root. Detail pages use `parentNavigatorKey: rootKey`, so they cover the whole shell.

### 5.3 Redirect rules

The router listens to `connectionControllerProvider` and re-evaluates on each change:

```mermaid
stateDiagram-v2
    [*] --> Loading
    Loading --> Start: no credentials
    Loading --> Home: credentials found
    Start --> Connect
    Connect --> Home: sign-in OK
    Home --> Start: disconnect
```

- Connection still loading → `/loading`.
- `/settings*` → always allowed.
- Connected and on a public route (`/loading`, `/`, `/connect`) → `/home`.
- Disconnected and on a connected route → `/`.

### 5.4 Shortcuts, the Widget and launch targets

A redirect cannot keep a target across `/loading`, so Shortcuts on the app icon and Widget buttons never navigate directly:

1. `AppShortcutsScope` (`features/shortcuts`, wraps the app) publishes the workflows the active Account's Capabilities allow (`launchWorkflowItemsProvider`; none while disconnected, or while Capabilities are being detected or failed), localized: to the app icon those with an icon (`appShortcutItemsProvider`; Upload file is Widget only), to the Widget all of them plus the "Open app" label (`homeWidgetContentProvider`). It hands each used Shortcut and each tapped Widget button to `pendingLaunchProvider` (`core/launch`) as the same `ShortcutLaunch`.
   - The Widget reads what the app wrote (Android SharedPreferences `home_widget`, iOS the App Group); the app writes it again whenever it changes, sign-out included, and asks the system to redraw it. It holds labels and links only, nothing from the Instance.
   - A button opens the app with a link `io.github.xxroxxerxx.paperlessai.widget://open/<action>` (Android: in an extra of an explicit intent to `MainActivity`; iOS: as a URL of that scheme, with `FlutterDeepLinkingEnabled` off). `homeWidgetAction` (`core/home_widget`) takes only the four known actions without anything else; any other link just opens the app. The native side holds the link until Dart asks for it, so a cold start keeps it.
2. `PendingLaunchController` keeps one `LaunchTarget`. It drops it when the connection settles on anything but `Connected`, when another Account becomes active first, or when an unlock is cancelled or fails. A Shortcut used while Settings show (outside the App Shell) is dropped as well.
3. `LaunchRunner` wraps the App Shell, so it runs only while connected. It opens the target once the app is in the foreground and the app lock is unlocked, and ignores it while a dialog, sheet or scan is open.

---

## 6. Connection and authentication

### 6.1 Connect flow (`features/connect`)

Signing in is the job of `InstanceSignIn` (`lib/core/instance/instance_sign_in.dart`, made by `instanceSignInProvider`), with one adapter per Instance Type: `fetchSsoOffers`, `withPassword`, `withSso` and `verifyTwoFactor`. A sign-in ends in a `SignInOutcome`: `SignedIn` with `Credentials`, or `TwoFactorRequired` with a challenge that goes back in with the code. The module keeps no state and stores nothing; `ConnectFlowController` hands the `Credentials` to `ConnectionController.connect` (6.2).

A two-step flow in `ConnectScreen`:

1. **Instance URL.** `InstanceUrl.parse` normalizes input (adds `https://` if no scheme, trims trailing slashes) and rejects `http://` unless **Allow local HTTP** is on (`LocalHttpNotAllowedError`), whitespace, query, fragment or user-info (`InvalidUrlError`). `ConnectionController.checkInstance` then calls `GET /api/session` without authentication and verifies: it is Paperless-AI, version ≥ 4.8.0, setup complete.
2. **Sign-in.** Username and password are sent to `POST /api/auth/token` together with the device name (`deviceNameProvider`), without `scopes`, so the Instance grants its default app scopes and issues a personal **API Key**.
   - If the Instance answers `twoFactor: true`, the screen shows an inline code prompt. The transient `ticket` is kept only in the flow's state; `verifyTwoFactor` exchanges ticket + code for the API Key.
   - Password and ticket are never persisted.
   - Instead of a password the user can paste an API Key (Paperless-AI) or API Token (Paperless-ngx). When Paperless-AI answers `PasswordSignInDisabledError`, the step switches to the API Key by itself.
3. **Single sign-on on Paperless-AI 4.10+.** `GET /api/session` names `login.appSso` (and the button label `login.sso`); `fetchSsoOffers` reads it after the URL check. `withSso` opens `/api/auth/oidc/login?app=1&redirect_uri=…&code_challenge=…&code_challenge_method=S256&state=…&device_name=…` in the system browser; the user confirms the app there, and the browser returns with a one-time `code` (or `error`, `error_description`) and the `state`. `InstanceAuth.exchangeSsoCode` posts `{ code, codeVerifier, deviceName }` to `POST /api/auth/token` for a personal API Key (`invalid_code` when it expired or was used). The app talks only to the Instance, so ADR 0003 holds. Paperless-AI shows a refusal of an app it does not allow in the browser, never to the app: after a closed browser the step shows the redirect URI to allow, with a copy button.
4. **Single sign-on on Paperless-ngx 3.0+** ([ADR 0006](adr/0006-sign-in-at-the-identity-provider-of-a-paperless-ngx-instance.md)). After the URL check, `fetchSsoOffers` reads `GET /api/auth/headless/app/v1/config`; each OpenID Connect provider gets a button. `withSso` (protocol in `lib/core/instance/paperless_ngx_sso.dart`):
   - reads the scope Paperless-ngx asks its provider for (`POST …/browser/v1/auth/provider/redirect` with a CSRF cookie and `Referer`, redirect not followed; falls back to `openid profile email`),
   - fetches the provider's discovery document and opens the authorization request (code + PKCE S256 + `state`, `redirect_uri` `io.github.xxroxxerxx.paperlessai:/oauth/callback`) in the system browser (`SsoBrowser`, `flutter_web_auth_2`),
   - exchanges the code at the provider's token endpoint (`IdentityProviderClient`: HTTPS only, no redirects, no Proxy Headers) for the `id_token`,
   - hands it to `POST …/app/v1/auth/provider/token`, which returns the user's API Token in `meta.access_token`, or a pending `mfa_authenticate` flow with a `session_token`; the code then goes to `POST …/app/v1/auth/2fa/authenticate` with `X-Session-Token`.
   Only the API Token is kept; cookies, PKCE values, provider tokens and the session token live for the one sign-in.

```mermaid
sequenceDiagram
    participant U as User
    participant C as ConnectScreen
    participant S as InstanceSignIn
    participant CC as ConnectionController
    participant I as Instance
    U->>C: URL
    C->>CC: checkInstance(settings)
    CC->>I: GET /api/session
    I-->>CC: version, archive, setupRequired
    U->>C: username + password
    C->>S: withPassword(...)
    S->>I: POST /api/auth/token
    alt 2FA required
        I-->>S: {twoFactor, ticket}
        S-->>C: TwoFactorRequired(challenge)
        U->>C: code
        C->>S: verifyTwoFactor(challenge, code)
        S->>I: POST /api/auth/token {ticket, code}
    end
    I-->>S: {token}
    S-->>C: Credentials
    C->>CC: connect(credentials)
    CC->>I: GET /api/session (x-api-key) + read probe
    CC->>CC: store URL + API Key, state = Connected
```

### 6.2 Connection check

`ConnectionController.connect(credentials)` runs `fetchUsableSession()` (reachable + supported + authenticated) and `checkReadAccess()` (the key must have the `read` scope). Only if both pass are the credentials written to the `CredentialStore` and the state switched to `Connected`. Errors are thrown as `InstanceError`s and shown by the screen (`instance_error_text.dart` maps them to localized messages). When the check fails, an API Key the app was just issued is revoked again; a pasted API Key and a Paperless-ngx API Token never are (`Credentials.revocable`).

### 6.3 Disconnect

`ConnectionController.disconnect()`:

1. best-effort revokes the API Key (`DELETE /api/auth/token`), never blocking on failure,
2. clears credentials, the `AppCache`, handed-over shared files (`ShareService`), the chat history, the Recent Searches, the pending-upload list and the local logs,
3. switches to `Disconnected` → the router returns to `/`.

### 6.4 Client lifecycle

`instanceClientProvider` builds one `InstanceClient` per `Connected` state (with an `onError` hook that writes sanitized log entries) and closes it when the connection changes. All repository providers watch it.

---

## 7. The Instance client

Requests to an Instance go through `InstanceTransport` (`lib/core/instance/instance_transport.dart`). Only the network layer uses it: `InstanceClient` speaks the Paperless-AI API on it, `PaperlessNgxClient` the Paperless-ngx API, and the single sign-on of Paperless-ngx its headless sign-in API. The one request that goes elsewhere is `IdentityProviderClient`'s, to the identity provider during that sign-in ([ADR 0006](adr/0006-sign-in-at-the-identity-provider-of-a-paperless-ngx-instance.md)).

### 7.1 Guarantees

- **HTTPS, or plain HTTP the user allowed.** The transport accepts an `InstanceUrl`, which holds `http://` only with **Allow local HTTP** turned on ([ADR 0004](adr/0004-local-http-on-request.md)). Plain HTTP connects only to an address in the home network or a VPN, checked on the resolved address by `localNetworkHttpAdapter` ([ADR 0009](adr/0009-plain-http-only-to-local-addresses.md)).
- **No redirects** (`followRedirects: false`): a 3xx is treated as `NotPaperlessAiError`, preventing silent downgrades or login-page captures.
- **The secret only in a header**: the API Key in `x-api-key`, the API Token in `Authorization`, never in URLs (thumbnails and files are fetched as bytes, not image URLs). No logging interceptor is installed.
- **15 s** connect/send/receive timeout; chat streams allow **60 s** of silence (the Instance sends a keep-alive every 15 s).
- **Every failure becomes an `InstanceError`**; the rest of the app never sees dio or socket exceptions.

### 7.2 Error model (`instance_error.dart`)

| Error | Cause |
|---|---|
| `InvalidUrlError` | URL input rejected |
| `LocalHttpNotAllowedError` | `http://` typed without **Allow local HTTP** |
| `InsecureUrlError` | Plain HTTP to a host outside the home network or a VPN, or an identity provider without HTTPS |
| `UnreachableError` | DNS/TCP failure, broken stream |
| `CertificateError` | TLS handshake failed |
| `TimeoutError` | No answer in time |
| `UnauthorizedError` | 401: key invalid, expired or revoked |
| `InvalidCredentialsError`, `PasswordSignInDisabledError` | Sign-in failures |
| `InvalidTwoFactorCodeError`, `TwoFactorTicketExpiredError`, `TwoFactorLockedError` | 2FA failures |
| `MissingScopeError(scope)` | 403 `scope_missing` (scope parsed from the message) |
| `ForbiddenError(code)` | Other 403 |
| `NotFoundError` | 404 |
| `ConflictError` | 409 (feature off, wrong archive mode) |
| `RateLimitedError(retryAfter)` | 429, `Retry-After` in seconds or HTTP date |
| `BadRequestError` | Other 4xx |
| `InternalError` | 5xx |
| `NotPaperlessAiError` | Non-JSON, HTML, redirect, malformed answer |
| `UnsupportedVersionError` | Instance older than 4.8.0 |
| `InstanceNotSetUpError` | Setup not completed |

None of them carries the API Key, so they are safe to log and display.

### 7.3 Request helpers

| Method | Use |
|---|---|
| `getJson`, `postJson`, `delete` | Plain JSON calls |
| `getPage<T>` | Cursor-paged lists: always sends `limit`, passes `cursor` back unchanged; the query must stay identical across pages (a cursor from another sort is rejected as `invalid_cursor`) |
| `getBinary` | Thumbnails and files; returns bytes + content type |
| `postMultipart` | Upload with fields, files, extra headers (`Idempotency-Key`) and send progress |
| `postEventStream` | Server-sent events (chat); cancelling the subscription closes the connection and stops the Instance |
| `probeScopes` | Side-effect-free scope probes (see §8) |

**Quiet requests** (Capability detection, sign-in) do not announce permission errors. All other `MissingScopeError`/`ForbiddenError`s are published on `permissionErrors`, which triggers a Capability re-check.

---

## 8. Capabilities

`lib/core/capabilities/capabilities.dart`. Features must read `capabilitiesProvider` instead of inspecting the archive mode or scopes.

### 8.1 Detection

`CapabilitiesController` runs on app start, after each connect, on `recheck()`, and whenever the client reports a permission error:

1. `GET /api/session` (authenticated) → version, archive mode, `archive.shareLinks`, `archive.shareLinkList`, `features.rag`, `features.calendar`, user.
2. **Scope probes**, sequential, each designed to be rejected by the Instance *after* its scope check and *before* doing anything:
   - `read`: `GET /api/documents?limit=1&count=false`
   - `write`: `POST /api/documents/bulk {}` (404/409 count as missing)
   - `chat`: `POST /api/rag/search {}`
   - `upload`: `POST /api/documents/upload {}`
   - `delete`: `DELETE /api/documents/-1`
   A 400/404/success means the scope is present; `MissingScopeError` means it is not.
3. `GET /api/libraries` if the archive has Libraries and the key can read.

### 8.2 Derivation

Each function gets an `Access` value: `available`, `missingPermission`, `disabledOnInstance`, or `noWritableLibrary`.

| Capability | Rule |
|---|---|
| `canRead` | `read` scope |
| `canWrite` / `canEditDocument(libraryId)` | `write` scope; with Libraries also write access (editor/owner/admin) to that Library |
| `canDelete` / `canDeleteDocument(libraryId)` | `delete` scope; with Libraries also write access (editor/owner/admin) to that Library |
| `documentChat` | `chat` scope; on Paperless-ngx as `archiveChat` |
| `archiveChat` | `chat` scope **and** `features.rag` on the Instance; on Paperless-ngx `settings.ai_enabled` of `GET /api/ui_settings/` (absent counts as off) **and** `view_document` |
| `aiSuggestions` | Paperless-ngx only: `settings.ai_enabled` **and** `change_document`. No entry point yet |
| `upload` | `upload` scope; with Libraries at least one writable Library |
| `calendar` | `read` scope **and** `features.calendar` |
| `shareLinksAvailable` / `canShareLinks(libraryId, userCanChange)` | Paperless-ngx: `view_sharelink` **and** `add_sharelink`, and the user may change the Document. Paperless-AI: Built-in Archive, `archive.shareLinks` (Paperless-AI 4.8.1+, switched on), `read` **and** `write` scopes; with Libraries also write access (editor/owner/admin) to that Library |
| `shareLinksOverview` | `canShareLinks()` (at least one writable Library when Libraries are enabled) **and** `archive.shareLinkList` (Paperless-AI 4.9.0+); on Paperless-ngx only `view_sharelink` |
| `canReadNotes` / `canAddNote(libraryId)` / `canDeleteNote` | Built-in Archive on Paperless-AI 4.8.1+ with `read` scope; adding also requires `write` scope and Library write access (editor/owner/admin); deleting requires `write` scope and Instance-reported `note.canDelete` |
| `canEditPages(libraryId, userCanChange, mimeType, hasArchive)` | `canEditDocument` **and** on Paperless-AI the Built-in Archive of 4.8.2+ with a PDF (or an archived PDF of an Office document or e-mail); on Paperless-ngx 2.18+ with a PDF original. `pageEditReplacesOriginal`: Paperless-ngx 2.x |
| `canStoreVersion(libraryId, userCanChange)` | `canEditDocument` **and** on Paperless-AI the Built-in Archive; on Paperless-ngx 3.0+. Lets other apps change a Document's file |
| `canSplitDocument(…)` / `canTrashSplitOriginal(libraryId)` | `canEditPages` and on Paperless-ngx `add_document`; moving the original to the Trash needs `canDeleteDocument` (on Paperless-ngx also ownership, told by a 403) |
| `canMergeDocuments` / `mergeBlocker(documents)` / `canTrashMergedOriginals(libraryId)` | Merge in the multiselect: Paperless-AI Built-in Archive 4.8.2+ with `write` and an editable Library, Paperless-ngx `add_document`; a selection needs at least two PDFs and, on Paperless-AI, one Library the user may change (`MergeBlocker` says why not); moving the originals to the Trash needs `canDeleteDocument` (on Paperless-ngx also ownership of all, told by a 403) |
| `hasLibraries`, `libraries`, `uploadLibraries` | Built-in Archive only |
| Semantic search | Paperless-AI only, as `archiveChat` (`semanticSearchAvailableProvider`) |

The UI hides or explains unavailable functions (`capabilities_text.dart`, `CapabilitiesStateView`, `ChatUnavailableView`).

---

## 9. Paperless-AI API reference

Every endpoint the app calls (all relative to the Instance URL, all with `x-api-key` once connected):

| Method & path | Purpose | Caller |
|---|---|---|
| `GET /api/session` | Discovery: version, archive mode, features, user, authenticated | `InstanceClient` |
| `POST /api/auth/token` | Sign in (username/password/deviceName) or complete 2FA (ticket/code) | `InstanceClient` |
| `DELETE /api/auth/token` | Revoke the API Key on disconnect | `InstanceClient` |
| `GET /api/libraries` | Readable Libraries and the user's role in each | `InstanceClient` |
| `GET /api/documents` | Cursor-paged Document list (`sort`, `q`, `tags`, `correspondent`, `documentType`, `createdFrom/To`, `addedFrom/To`, `library`, `limit`, `cursor`) | `DocumentsRepository` |
| `GET /api/documents/facets` | Counts behind filter options for the current query | `DocumentsRepository` |
| `GET /api/documents/:id` | Document detail; also Processing Status polling | `DocumentsRepository`, `UploadRepository` |
| `GET /api/documents/:id/file` | Original file bytes | `DocumentsRepository` |
| `GET /api/documents/:id/thumb` | Thumbnail bytes | `DocumentsRepository` |
| `PATCH /api/documents/:id` | Change metadata `{title?, created?, correspondent?, documentType?, storagePath?, tags?, libraryId?, customFields?}` (names, resolved in the Document's Library; `customFields` as `[{field_name, value}]` with text values, merged into the Document's; returns `{document, notes}`, `notes` naming values it dropped) | `DocumentsRepository` |
| `POST /api/documents/bulk` (`action: edit`) | Bulk metadata change `{ids, edit: {addTags?, removeTags?, correspondent?, documentType?}}`; returns `{ok, failed: [{id, error}]}` | `DocumentsRepository` |
| `DELETE /api/documents/:id` | Delete a Document | `DocumentsRepository`, `ArchiveBrowser` |
| `GET /api/documents/:id/file?original=true` | The original file, for other apps | `DocumentVersions` |
| `POST /api/documents/:id/versions` | Multipart (`file`): store a changed file as a new version (Built-in Archive) | `DocumentVersions` |
| `GET /api/share-links` | Cursor-paged Share Links across all writable Libraries (`expired`, `libraryId`, `limit`, `cursor`) | `DocumentsRepository` |
| `GET /api/documents/:id/share-links` | Share Links of a Document | `DocumentsRepository` |
| `POST /api/documents/:id/share-links` | Create a Share Link `{expiresInDays \| expiresAt: null, fileVersion}` | `DocumentsRepository` |
| `DELETE /api/share-links/:id` | Revoke a Share Link | `DocumentsRepository` |
| `GET /api/documents/:id/notes` | List notes on a Document (Built-in Archive, 4.8.1+) | `DocumentsRepository` |
| `POST /api/documents/:id/notes` | Add a note `{text}` (returns the updated notes list) | `DocumentsRepository` |
| `DELETE /api/documents/:id/notes/:noteId` | Delete one note | `DocumentsRepository` |
| `POST /api/documents/:id/pages` | Turn, remove and reorder pages `{pages: [{page, rotate?}]}` (pages of the current PDF, 1-based, in their new order; Built-in Archive, 4.8.2+); a new version, returns `{ok, version, pages, comment}` | `DocumentPagesRepository` |
| `POST /api/documents/merge` | Merge `{ids, title?, deleteOriginals}` in the order given into a new Document with the metadata of the first and the tags of all; all in one Library (else 400), which needs the editor role; `deleteOriginals` needs the `delete` scope; returns `{documentId}` | `DocumentPagesRepository` |
| `POST /api/documents/:id/split` | Split into new Documents `{parts: [[page, …], …], deleteOriginal}` (pages of the current PDF in their order; pages in no part are left out; `deleteOriginal` needs the `delete` scope); returns `{documents: [id, …]}`, titled "… (1/n)" | `DocumentPagesRepository` |
| `POST /api/documents/:id/versions/:version/activate` | Make an earlier version current again (Undo after Edit pages; the version before comes from `current_version` of `GET /api/documents/:id`) | `DocumentPagesRepository` |
| `POST /api/documents/upload` | Multipart upload, one file per request, `Idempotency-Key` header | `UploadRepository` |
| `GET /api/metadata` | Names of tags, correspondents, document types; Custom Field definitions (`data_type`, `extra_data.default_currency`, `extra_data.select_options`) | `DocumentsRepository` |
| `POST /api/rag/search` | Semantic search `{query}` | `DocumentsRepository` |
| `POST /api/rag/chat` | Archive Chat (SSE) `{question, history, filters?}` | `ChatRepository` |
| `GET /api/rag/filters` | Allowed Archive Chat filter values | `ChatRepository` |
| `POST /api/chat/document/:id` | Document Chat (SSE) `{message, history}` | `ChatRepository` |
| `GET /api/calendar` | Dates found in Documents (`from=YYYY-MM-DD`) | `CalendarRepository` |
| `GET /api/users/:id/avatar` | Profile picture (path from session, fetched as bytes) | Overview avatar |

---

## 10. Features

### 10.1 Overview (`features/home`)

The first tab. A floating search app bar (a full-width `OverviewSearch` with the `UserAvatar` inside its trailing edge, which opens Settings) over a greeting, recent Documents, upcoming Calendar dates and recent chats. The avatar bytes come through the Instance client; without a picture it shows initials on `primaryContainer`.

### 10.2 Documents (`features/documents`)

- **Query model.** `DocumentQuery` is an immutable value (sort, keyword text, `TagFilter` with any/all/none, correspondents, document types, created/added `DayRange`, Library). Any change restarts paging from the first page because cursors are query-bound. Changing the Library drops tag/correspondent/type filters, since those ids are namespaced per Library.
- **List.** `DocumentListController` loads pages of 25 via `getPage`; list or grid view (`DocumentViewMode`, persisted as preference `documents_view_mode`).
- **Filters.** `AppFilterSheet` with categories Tags | Correspondent | Document type | Date, option counts from `/api/documents/facets`, names from `/api/metadata`.
- **Semantic search.** `POST /api/rag/search`, no paging or filters; results shown with snippets (`SnippetText` renders `<mark>` highlights as text, never HTML). Requires the `chat` scope.
- **Recent Searches.** `searchHistoryProvider(SearchKind)` (`core/search_history/`) keeps the last 10 submitted searches per kind, newest first: trimmed, blank ones ignored, repeats deduplicated case-insensitively and moved to the top. `searchDocumentsFor` records keyword searches (Documents field and Overview), `SemanticQueryController.set` semantic ones (including words carried over into the sheet). Only submitted searches are recorded, never keystrokes, and nothing is sent to the Instance. While the Documents search field has the focus (`documentsSearchDraftProvider`), the keyword Recent Searches starting with its words take the place of the list; the blank semantic sheet shows the semantic ones instead of the prompt (`RecentSearches`).
- **Detail.** Metadata, tags (tapping filters the list), Custom Fields, edited in Edit details (`custom_fields` of `GET /api/documents/:id` resolved against the `/api/metadata` definitions of the Document's Library and formatted by `formatCustomFieldValue`; unknown types and missing definitions fall back to plain text), PDF viewer (`pdfrx`) or image, share / open in another app, Document Chat entry, delete (with confirmation, only if `canDeleteDocument`).
- **Edit pages.** Only if `canEditPages`: the detail screen's menu opens `DocumentPagesEditorScreen`, a grid of the PDF's pages drawn on the device by `pdfrx` (`pdfPagesLoaderProvider`; Paperless-AI's page image endpoint is not used). Each page turns by 90° (Turn right button, Turn left in its menu), is removed (at least one remains) or moves by long-press drag, its menu (Move earlier/later) or the same screen-reader actions. Save is enabled only after a change; leaving with changes asks first. The editor never uses the cached or offline file: `editableDocumentFileProvider` reads it from the Instance (`DocumentPagesRepository.loadFile`) with its revision (`current_version` on Paperless-AI, `original_checksum` and `archive_checksum` of the metadata on Paperless-ngx). Saving and splitting read the revision again first and send nothing when it changed (`DocumentFileChangedError`). `DocumentPagesRepository` sends the result: Paperless-AI `POST /api/documents/:id/pages` stores a new version at once and the snackbar offers Undo (activating the version before). Paperless-ngx edits the original in its task queue with `update_document: true`: API v10 (3.x) `POST /api/documents/edit_pdf/`, answered with a `task_id` followed through `GET /api/tasks/`; API v9 (2.18–2.20) `POST /api/documents/bulk_edit/` with `method: edit_pdf`, which replaces the original at once (confirmed first in a dialog) and answers without a task, so the app waits until `archive_checksum` of `GET /api/documents/:id/metadata/` changes. `DocumentPageEditController` checks every 2 s with a progress bar under the detail's app bar (for about five minutes at most; an edit not done by then keeps the file on the device and is followed again on the next start or Account switch, until it is given up 7 days after it was sent, or after 1 hour when the Instance does not list its task), then reads the file and thumbnail again (`refreshFiles`), refreshes every view (`DocumentInvalidation.documentFileChanged`) and replaces a pinned Document's offline copy with the file just read; when it could not be read, the offline copy is dropped (`dropOfflineCopy`, the pin stays) so the old pages are not shown or edited again. A 403 on Paperless-ngx says that only the Document's owner may edit its pages.
- **Split.** Where `canSplitDocument` holds, a page's menu places a split mark before it (not before the first page); marks stay in place while pages move, and removing the only page of a part drops its mark, so every part keeps a page. With marks, Save becomes Split and opens a compact sheet: how many new Documents and, when `canTrashSplitOriginal`, Move the original to the Trash (off). Paperless-AI: `POST /api/documents/:id/split` with the parts; `/split` does not turn pages, so when a part turns one the pages are first saved as a new version with `/pages`, the parts sent as runs of its pages, and the version before made current again (unless the original went to the Trash), also when the split fails. Only when that fails too does the app read the original's file again. A Paperless-ngx 2.x split without a task refreshes the Document list at once. The snackbar offers Open for the first new Document; there is no Undo. Paperless-ngx: `edit_pdf` as for Edit pages with each page's part as `doc`, `update_document: false`, `include_metadata: true` and `delete_original`; a returned task is followed and then the Document list refreshed. With the original trashed, the app returns to the Document list. Its pin, offline file and Document Chat are removed once the Instance confirmed the trashing: on Paperless-AI with its answer; on Paperless-ngx, whose task only queues the new Documents, once its Trash lists the original (`followTrashedOriginals`, read every 10 s for about five minutes; a 404 for the original proves nothing, as a proxy may send it). An original not listed by then keeps them. What the app keeps of a trashed or purged Document is decided in `DocumentInvalidation` only.
- **Share Links.** Only if `canShareLinks` for the Document's Library: a sheet (`ShareLinksSheet`, `shareLinksProvider`) creates links (1 day, 7 days by default, 30 days, 1 year or until revoked; archived PDF or original file when `has_archive`), lists them with status, downloads, last access and creator, and copies, shares (`ShareService.shareText`, not for expired links) or revokes them after confirmation. Links without an `http(s)` URL are dropped. The **Share links** tab is the app-wide overview where `Capabilities.shareLinksOverview` holds (Paperless-AI 4.9.0+, Paperless-ngx) (`ShareLinksOverviewScreen`, `shareLinksOverviewProvider`) with Active/Expired filter, cursor paging, pull-to-refresh, row tap to open the Document, copy/share/revoke actions and two-way invalidation with `shareLinksProvider(documentId)`.
- **Document Notes.** Built-in Archive on Paperless-AI 4.8.1+ (`canReadNotes`): an app bar action with a `Badge.count` from `note_count` opens `DocumentNotesSheet` (`documentNotesProvider`) to read notes newest first with selectable text, add notes when `canAddNote` holds for the Document's Library, and delete notes with confirmation when `canDeleteNote` holds, keeping `documentDetailProvider` in sync.
- **Swipe to delete.** In the list, swiping a Document row towards the end (or the screen-reader action "Delete") asks for confirmation and then deletes it, only if `canDeleteDocument` for its Library; it is off while selecting several (`document_list_view.dart`).
- **Multi-select.** Long-press starts selecting several Documents to delete them together (`document_multiselect.dart`); the selection resets when the connection or query changes.
- **Merge.** Where `canMergeDocuments` holds, the multiselect app bar has Merge selected (`DocumentMergeButton`), enabled with two or more selected; `mergeBlocker` tells in a snackbar why a selection cannot be merged (not all PDFs, several Libraries). `DocumentMergeSheet` lists the selected Documents in list order in a `ReorderableListView` (drag handle; its own screen-reader move actions), a title field on Paperless-AI only and, when `canTrashMergedOriginals`, Move the originals to the Trash (off). `DocumentMergeController` sends it through `DocumentPagesRepository.mergeDocuments`: Paperless-AI `POST /api/documents/merge`, after which the new Document opens; Paperless-ngx API v10 `POST /api/documents/merge/` and API v9 `bulk_edit` with `method: merge`, both with `metadata_document_id` (the first), `delete_originals` and `archive_fallback: true`, without a title (the Instance names the result "… (merged)"). A returned task is followed like a page edit, then the Document list is refreshed. Trashed originals lose their pin, offline file and Document Chat as after a split. A 403 says that merging needs adding Documents and trashing the originals ownership of all. There is no Undo.
- **Caching.** Thumbnails (`thumb/<id>`) and files (`file/<id>`) go read-through the `AppCache`; reopening a Document is instant.
- **Split view.** From `AppBreakpoints.expanded` width on, the open Document is shown beside the list (selected row/card styling, see design.md).

### 10.3 Chat (`features/chat`)

**Transport.** Both chats stream server-sent events. `parseChatEvents` turns text chunks into typed `ChatEvent`s, joining split events, skipping comments (`: ping`), unknown fields/types and malformed JSON:

| Event | Meaning |
|---|---|
| `ChatStatus(message, step)` | Transient progress text ("Searching…"; `step` is null for a text the app does not know), replaced by the next status or the answer |
| `ChatSources([...])` | Archive Chat only, once before the text (Paperless-ngx: after it): cited Documents with number, title, snippet, score |
| `ChatDelta(text)` | Next piece of the answer (Markdown) |
| `ChatDone` | Answer complete |
| `ChatStreamError(message)` | Instance failed while answering (free text) |

**Paperless-ngx (3.x with AI on).** `ChatRepository` has one implementation per Instance Type. `PaperlessNgxChatRepository` sends every question to `POST /api/documents/chat/` as `{q, document_id?}`. The endpoint knows neither earlier turns nor filters (`answersFollowUps` and `hasFilters` are false: the chat says that each question stands alone, and the filters are hidden). It answers with `text/event-stream` but refuses that in `Accept` (406), so the JSON `Accept` of every request stays. The body is bare Markdown without event framing, ending in `\n\n__PAPERLESS_CHAT_METADATA__{"references":[{"id","title"}]}` when there are references; `parsePaperlessNgxChat` splits it, also when the delimiter is cut across chunks, and turns the two fixed "Sorry, …" texts into a `ChatStreamError`. It sends no keep-alive, so 5 minutes of silence are allowed. Its Sources have no passage and are not cited in the text by number (`ChatSource.citedInText` false): tapping one opens the Document at once. Document Chat leaves out the reference to its own Document. A refusal because AI is switched off re-checks the Capabilities, and questions are limited to 4000 characters (`maxQuestionLength`). Whether chat was available is remembered as `Account.hasChat`, which decides on the Chat tab; saved chats stay readable from the Overview without it.

**Controllers.** `ChatController` (abstract) holds one conversation: ask, stop (cancels the stream → closes the connection), regenerate the latest answer, load/continue from history. Up to `ChatRepository.maxHistory` (50) earlier successful turns are sent with each question. `ArchiveChatController` adds filters (date range, correspondent, document type — no tags, the endpoint does not support them); `DocumentChatController` is a `NotifierProvider.family` keyed by Document id and not disposed when unwatched, so returning to a Document continues its conversation.

**Sources.** Answers cite `[n]`; sources render as action chips that open the Document.

**History.** Every ended answer is saved via `ChatHistoryController` to the `ChatHistoryStore` (one JSON file per conversation). Failed answers are not saved; a regenerate replaces the saved answer only once the new one succeeds. The history screen lists Archive and Document Chats, newest first, with delete / delete all. Disconnecting deletes the entire history.

### 10.4 Upload (`features/upload`)

**Entry points.** File picker and photos (`DocumentPicker`), share sheet and "Open with" (`ShareIntake` → `SharedFilesInbox`, on iOS also the Share Extension), and camera scan (`scan_capture.dart`). All of them end in `UploadEntry.enqueue(files)`, which queues the files at once and shows a Snackbar with a View action to the Uploads screen; there is no upload form (removed in #87). Shares that arrive before the app is connected wait in the inbox and are queued after connecting; signing out drops those still waiting. The intake deletes its copy of each file once that is queued or dropped. Watched Folders queue their files from the background run (`StoreUploadQueue`). The Instance assigns title, tags, correspondent and document type after processing.

**Upload Library.** In the Built-in Archive with Libraries, each Account has an upload Library: Settings > *Upload Library*, "Instance default" (the default) or one of `Capabilities.uploadLibraries`. It is offered only when `Capabilities.canChooseUploadLibrary` (Built-in Archive, uploads allowed, at least two writable Libraries), and also while a chosen Library is no longer available, so another can be picked; never in Companion Mode or on Paperless-ngx. Uploads never ask. The choice is kept on the device per Account (`UploadLibraryStore`, id and name) and deleted on sign-out; nothing is stored on the Instance.

- The Library is resolved when a file enters the queue and kept on its entry (`UploadItem.library`), so a retry goes to the same place, also in a later background run.
- Each Watched Folder has its own *Library* in its action menu (offered under the same conditions): "As in the Account" (the default, `WatchedFolder.library` null) follows the Account's upload Library, also after it changes; a chosen Library is kept with the folder in its `WatchedFolderStore` and deleted with it. Its files enter the queue with the folder's Library (`WatchedUploadQueue.enqueue(libraries:)`), in the app and in the background run alike. The folder's row names the Library its files go to.
- When a file of a folder with its own Library goes to the Instance's default Library in its place (see below), the background run posts **one** notification for that folder (`WatchedFolderAlerts.libraryUnavailable`; while the App Lock is on it names neither folder nor Library) and marks the folder (`WatchedFolder.libraryAlerted`). Choosing the folder's Library again, or a file reaching that Library again, lets a later loss be told again. A folder that follows the Account is not told about: its entries in Uploads say so. The background run checks the Library against the Capabilities it detects for the Account at the start of the send.
- `uploadToLibrary` sends it as the multipart field `libraryId` (Paperless-AI 4.8+); without a chosen Library the field is left out and the Instance uses its default Library. The app and the background run both send through it.
- A chosen Library missing from the current `uploadLibraries` (deleted, or no write access) is left out. When the Instance still refuses it (stale Capabilities: 403 or 404, a 400 whose message names the Library, or the file `rejected` with a reason naming it, such as "Library not found"), the file is sent once more without it, with the same `Idempotency-Key`. Any other rejection is about the file and is not sent again. Either way the entry is marked `sentToDefaultLibrary` only when the file was stored or handed on; a duplicate is not marked.
- The Uploads list names each entry's Library when the Account has Libraries ("Library: Company", or "Instance default Library (Company not available)"), and with at least two writable Libraries a "Target: …" chip opens the same choice, above the list and on the empty screen.

**Queue (`UploadController`).**

- Files are sent **one per request, sequentially**, each with a random 128-bit `Idempotency-Key`; per-file progress is shown.
- Results: `UploadStored(id)`, `UploadDuplicate`, `UploadRejected`, `UploadFailed`, `UploadForwarded` (Companion Mode — nothing to follow).
- **Retry** reuses the same key. If the previous attempt failed without an answer (timeout/unreachable), a `duplicate` result naming a Document is treated as the stored file itself.
- **Processing Status** (Built-in Archive with `read`): polled every 3 s via `GET /api/documents/:id`, only while the app is in the foreground (`ProcessingPoller`, `PollSchedule`), immediately on resume; failed checks back off exponentially and eventually stop until the user retries. 404 or missing scope stops tracking.
- Documents still processing are kept in the `PendingUploadStore` and checked again on next start.
- The controller lives as long as the connection, so results survive closing the form.

### 10.5 Camera scanner (`features/scan`, `core/scan`)

`DeviceDocumentScanner` uses the system scanner (ML Kit on Android, VisionKit on iOS) with edge detection and perspective correction, up to 100 pages per session, and returns one PDF which is read into memory and deleted from disk. Before the first iOS camera prompt the app explains why it needs the camera; if access is denied it offers the system settings (`paperless_ai/camera` channel). On Android the Play-services scanner handles the permission itself.

### 10.6 Calendar (`features/calendar`)

`GET /api/calendar` returns dates (appointments, due dates, deadlines) each tied to a Document. Shown as Upcoming / Past (button group), grouped by month, each with a day badge and the source Document. Available only with `read` scope and date recognition switched on at the Instance.

### 10.7 Settings (`features/settings`)

Groups: connection (Instance page with address, archive mode, version, user; disconnect), appearance (theme mode System/Light/Dark, accent System/indigo/iris/ocean/emerald/amber/rose — preferences `theme_mode`, `accent`), app lock, about (a **Report Issue** row that opens a GitHub issue prefilled with the app version, platform and Instance version — no logs or personal data; **Rate the app**; source repository; licences), and **local logs** (`AppLogsScreen`: view, copy/share with a diagnostic header, clear).

**Store review** (`features/store_review`, `core/store_review`, [ADR 0011](adr/0011-store-review-through-os-apis.md)): `reviewPromptTriggersProvider` watches the upload queue and the connect flow, and `ReviewPrompt` decides. It asks the OS for its review prompt right after a manual upload, only with 5 manual uploads, 7 active days, an install from a store, no request for this version or in the last 90 days, and no failed upload or sign-in since the app was started. **Rate the app** opens the store listing, or the GitHub repository for a sideloaded APK and, until `appStoreId` is set, on iOS.

### 10.8 App lock (`features/app_lock`, `core/lock`)

- Off by default. Turning it on requires a successful device authentication, so nobody can enable a lock they cannot open.
- Biometrics with device-PIN fallback (not biometric-only).
- Re-locks after the chosen background time: immediately, 1, 5 or 15 min (default 1 min). The system prompt itself sending the app to background does not count.
- If the device has no screen lock, the app opens unlocked and marks the lock as inactive (the owner is never locked out).
- While locked or inactive in the switcher, `AppLockGate` paints a cover; on Android, the `paperless_ai/app_lock` channel disables the recents screenshot on Android 13+ and toggles `FLAG_SECURE` on Android 8–12.

### 10.9 Android's file picker (`features/documents_provider`)

`ArchiveDocumentsProvider` (Kotlin, authority `<application id>.documents`) offers every Account as a location in the system's file picker ([ADR 0010](adr/0010-archive-in-androids-file-picker.md)). Android only, always on.

- **Kotlin side:** `ArchiveEngine` starts the headless engine with `documentsProviderMain` and lets go of it after 60 s without a request. `ArchiveListings` loads folders page by page. `ArchiveWrites` keeps files other apps write until they are handed over. `ArchiveProviderState` holds what the app published, `ArchiveLock` and `ArchiveUnlockActivity` the app lock.
- **Dart side:** `ArchiveChannel` answers the calls with `ArchiveBrowser`, which works for any signed-in Account, not only the active one. `ArchiveEntryId` names a folder or Document (`doc/42`, `tag/7/2`) and must stay readable: other apps keep these ids. `DocumentVersions` reads originals and stores new versions on both APIs.
- **App side:** `DocumentsProviderScope` publishes `ProviderState` (Accounts, upload right, app lock, texts) and applies the changes `ArchiveChangeSignal` reports.
- New files go into the Account's upload queue. A changed file that cannot be stored as a version goes there as a new Document, with a notification.

### 10.10 The iOS Files app (`features/file_locations`)

The File Provider extension `FileProviderExtension` offers every Account as a location in the Files app ([ADR 0012](adr/0012-swift-client-for-the-ios-files-app.md)). iOS 16+, not while the app lock is on, and not for an Account over plain HTTP.

- **App side:** `FileLocationsScope` publishes `FileLocationsState` (Accounts with credentials, rights, pinned Documents, texts) through `FileLocations`; `ios/Runner/FileLocations.swift` keeps one Keychain item and one `NSFileProviderDomain` per Account. `fileLocationsChangedProvider` makes the system look for changes and download the pinned Documents; `DocumentInvalidation` calls it. Changes made in the Files app come back as `ArchiveChange`.
- **`ios/ArchiveCore`:** a Swift package with everything that needs no File Provider: `InstanceHTTP`, `PaperlessAiAPI` and `PaperlessNgxAPI`, `ArchiveBrowser` (folders), `ArchiveWriter` (changes), `SnapshotStore` (what the system was told, unique names), `WriteLog` (changes on their way). Test it with `swift test --package-path ios/ArchiveCore` on a Mac; CI does. A new file there also has to be added to the `FileProviderExtension` target; a Dart test checks it.
- **`ios/FileProviderExtension`:** translates between the system and ArchiveCore. The system keeps the copies and repeats what failed; nothing goes through the upload queue.
- A change to either API, to signing requests or to the connection rules has to be made in Dart and in Swift.

---

## 11. Data kept on the device

Everything marked *per Account* belongs to one Account: its key or directory name ends in `-<accountId>` (`accountScoped`), except for the Account of the former single-account versions, which keeps the plain name. "Sign-out" means signing out of that Account.

| Data | Where | Lifetime |
|---|---|---|
| Accounts: URL, Instance Type, user, API Key or API Token, Proxy Headers, Client Certificate (PKCS#12 file and password) | One JSON record `accounts` in the Keychain (`first_unlock_this_device`) / Android encrypted storage | Until sign-out; wiped on first launch after reinstall |
| Thumbnails, Document files, avatar (per Account) | `<cache dir>/instance_cache/` | Until cleared by OS or sign-out |
| Pinned Documents: details, file, thumbnail (per Account) | `<support dir>/pinned_documents/` | Until unpinned or sign-out |
| Handed-over shared file (at most one) | `<cache dir>/shared/` | Replaced on next hand-over; deleted when switching Accounts or signing out |
| Copies of files shared into the app | Android `<cache dir>/shared_intake/`, iOS App Group container (`shared_intake/` once taken) | Until queued or dropped (also on sign-out); leftovers deleted on app start |
| Chat history (per Account) | `<support dir>/chat_history/<id>.json`, atomic write (tmp + rename) | Until deleted or sign-out |
| Recent Searches (keyword, semantic; max 10 each; per Account) | Shared preferences `search_history_keyword` / `search_history_semantic` | Until removed, cleared or sign-out |
| Upload queue (per Account) | Shared preferences `upload_queue` (replaces `pending_uploads` of older versions) | Until processed, removed or sign-out |
| Copies of the files waiting in the upload queue (per Account) | `<support dir>/upload_staging/` | Until uploaded, cancelled or sign-out |
| Files other apps are saving or changing, with a record of the Account id and file name; Android | `<files dir>/documents_provider/` | Until handed over to the Instance or the upload queue, or sign-out; given up ones a day |
| Files handed to the file picker; Android | `<cache dir>/documents_provider/` | Deleted when opened; leftovers when the engine starts |
| Notice that a changed file was kept as a new Document, when notifications are not allowed (no names); Android | Shared preferences `provider_change_kept` | Until the app told it |
| Locations for the file picker: Account ids, user names, hosts, upload right, app lock time, texts; Android | Shared preferences file `documents_provider` | Per Account until sign-out |
| Locations in the Files app: a copy of the Account, its rights, texts and pinned Document ids; iOS, per Account | Keychain, service `io.github.xxroxxerxx.paperlessAi.files`, group shared with the extension only | Until sign-out or while the app lock is on; leftovers deleted on app start |
| What the Files app extension told the system and is changing (ids, versions, checksums); iOS, per Account | App Group container `file_locations/<accountId>/` | As the location |
| Copies of names and opened, saved or pinned files; iOS, per Account | Kept by the system for the location | Removed with the location; the system may free files earlier |
| Upload Library (Library id + name; per Account) | Shared preferences `upload_library` | Until changed or sign-out |
| Page edits the Instance still processes (per Account) | Shared preferences `pending_page_edits` | Until processed, given up (7 days at most once the Instance answers) or sign-out |
| Watched Folders and their settings, path cache (path, size, modified time, SHA-256 of each file), upload record (SHA-256 of files already handled), declined files not in the record yet (path, size, modified time); Android, per Account | `<support dir>/watched_folders/watched_folders.json` | Folder, path cache and declined files: until the folder is removed; upload record: until sign-out |
| Locks shared by the app and the background run (names only) | `<support dir>/locks/` | While held; an abandoned one counts as free after two minutes |
| Settings: theme, accent, Document view mode and sort order, app lock, Reminders | Shared preferences `theme_mode`, `accent`, `documents_view_mode`, `documents_sort`, `app_lock_*`, `calendar_reminders_*` | Until uninstall |
| Review prompt: number of manual uploads and active days, last active day, time and app version of the last request | Shared preferences `review_*` | Until uninstall |
| Install marker | Shared preferences `has_launched` | Until uninstall |
| Diagnostic log | `<support dir>/logs/app_logs.jsonl`, max 500 entries, messages ≤ 300 / details ≤ 1200 chars | Until cleared or signed out of the last Account |

**Backups:** Android sets `android:allowBackup="false"`. On iOS, the directories written through `PrivateFileDirectory` (chat history, pinned Documents, staged uploads, Watched Folders, logs) are excluded via the `paperless_ai/backup` channel, and the OS never backs up the cache directory. Shared preferences are not excluded, so an iOS backup can hold settings, Recent Searches and the upload queue's entries. The Keychain record stays on the device.

A change to this table usually needs the same change in [PRIVACY.md](../PRIVACY.md), in both languages.

---

## 12. Security and privacy

- **Who the app talks to:** only the Instance of each Account ([ADR 0003](adr/0003-talk-to-paperless-ai-or-paperless-ngx-api.md)). The one exception is the identity provider a Paperless-ngx Instance names, and only during sign-in ([ADR 0006](adr/0006-sign-in-at-the-identity-provider-of-a-paperless-ngx-instance.md)). The background run contacts the Instances of all Accounts with Watched Folders, not just the active one ([ADR 0008](adr/0008-watched-folders-in-the-background.md)). On Android, Google's ML Kit document scanner sends technical usage data to Google, not the scanned pages.
- **Transport:** HTTPS by default, no redirects followed, TLS errors reported as `CertificateError` (no user override). User-installed CAs are trusted in addition to the system's.
- **Local HTTP:** `InstanceUrl.parse` accepts `http://` only with **Allow local HTTP** turned on, and `localNetworkHttpAdapter` connects only to addresses in the home network or a VPN, checked on the resolved address ([ADR 0004](adr/0004-local-http-on-request.md), [ADR 0009](adr/0009-plain-http-only-to-local-addresses.md)). The Instance page marks such an Account as **Unencrypted (HTTP)**.
- **Credentials:** the API Key or API Token, Proxy Headers and Client Certificate are stored only in secure storage. Account passwords, 2FA tickets and an identity provider's tokens live only in memory. `Credentials.toString()`, `SignInSuccess.toString()` and similar redact secrets.
- **Secrets in headers only:** the API Key (`x-api-key`) or API Token (`Authorization`) is never in URLs, cache keys or logs; images are fetched as bytes.
- **Proxy Headers and Client Certificate:** go only to the Instance they belong to, never to an identity provider ([ADR 0005](adr/0005-proxy-headers.md), [ADR 0007](adr/0007-client-certificate.md)).
- **Single sign-on:** runs in the system browser with PKCE, never in a WebView.
- **Least privilege:** the app asks for default app scopes and hides what the key cannot do; it re-checks Capabilities whenever the Instance refuses a request.
- **Sign-out:** deletes the Account's credentials and local data and releases the access to its Watched Folders. An API Key the app was issued is revoked on the Instance, best effort. A pasted API Key and a Paperless-ngx API Token stay valid there.
- **Reinstall safety:** the install marker prevents reuse of Keychain leftovers.
- **Logs:** Instance errors are logged with method, path and error type, never headers, bodies, keys or Document content. Uncaught errors are logged with their stack trace. Every entry goes through `redactLogText`, which also masks Proxy Header values, and is then truncated. Logs leave the device only when the user copies or shares them.
- **Rendering:** snippets and chat content are treated as text/Markdown; HTML from the Instance is never rendered.
- **App switcher:** content hidden when the lock is on.
- **Notifications:** local only, no push service. With the app lock on, Reminders and Watched Folder alerts name no Document, file, folder or Library; the upload progress never does.
- **File access:** files the user picks, shares or opens with the app, and on Android the Watched Folders the user selected, read through the system's folder access (`content://` tree URIs).
- **Files app (iOS):** the extension has the published copy of the credentials and follows the rules of the Dart clients. The system shows names and downloaded files without asking the app, so there is no location while the app lock is on ([ADR 0012](adr/0012-swift-client-for-the-ios-files-app.md)).
- **File picker (Android):** only the system can browse `ArchiveDocumentsProvider` (`MANAGE_DOCUMENTS`); another app gets the single Document or new file the user picked. Browsing asks for the screen lock while the app lock is on; files already handed out stay readable until the Document is deleted or its Account signed out ([ADR 0010](adr/0010-archive-in-androids-file-picker.md)).
- **Android permissions:** the app and its plugins declare `INTERNET`, `ACCESS_NETWORK_STATE` (metered network), `RECEIVE_BOOT_COMPLETED`, `POST_NOTIFICATIONS`, `VIBRATE`, `USE_BIOMETRIC` / `USE_FINGERPRINT`, and `WAKE_LOCK` / `FOREGROUND_SERVICE` / `FOREGROUND_SERVICE_SHORT_SERVICE` (background work). Storage and media read permissions pulled in by plugins are removed in the manifest.

See [SECURITY.md](../SECURITY.md) for reporting vulnerabilities and [PRIVACY.md](../PRIVACY.md) for the privacy policy.

---

## 13. Localization

- ARB files: ten languages in `lib/l10n/`, with `app_en.arb` as the template; [translations.md](translations.md) lists them with their terminology and rules. Config in `l10n.yaml`; output in `lib/l10n/generated/` (generated by `flutter pub get`, excluded from analysis).
- The app follows the device language and falls back to English (`resolveLocale` in `core/l10n/resolve_locale.dart`); tests can force a locale via `PaperlessAiApp(locale:)`.
- Delegates are listed explicitly because `material_ui`/`cupertino_ui` widgets need their own localization delegates, not the SDK ones.
- To add a string: add the key to **all ten** language ARB files, run `flutter pub get`, use `AppLocalizations.of(context).<key>`.
- Messages the Instance sends (chat status texts, stream errors) are English and shown as they are.

---

## 14. Theme and design system

The UI follows native Material 3 ([ADR 0002](adr/0002-native-material-3.md)); the full rulebook is [design.md](design.md). In code:

- `core/theme/app_tokens.dart` — spacing, shapes, sizes and component tokens, each documented with the Jetpack Compose token it comes from.
- `core/theme/accent_tokens.dart`, `accent_controller.dart` — accent presets and the System (dynamic colour) option.
- `core/theme/app_theme.dart` — builds light and dark `ThemeData` once from the seed (`DynamicSchemeVariant.tonalSpot`; `vibrant` for the Indigo accent).
- `core/widgets/` — the `App*` wrappers every screen must use.

---

## 15. Testing

Run with `flutter test`; CI runs it on every push and PR.

### 15.1 Layout

`test/` mirrors `lib/` (`core/`, `features/`, `app/`) plus `test/platform/` (checks on `AndroidManifest.xml`, app-lock and camera platform wiring) and `test/support/`.

### 15.2 Fakes at the seams

Tests replace the real world only at the seams listed in [§4.3](#43-seams-at-a-glance):

- **`FakeInstance`** (`test/support/fake_instance.dart`) is a dio `HttpClientAdapter` that simulates a Paperless-AI Instance: archive mode (Built-in / Companion), API Keys with scopes, users, Libraries, rate limits, network failures (unreachable, certificate, timeout), upload outcomes, SSE chat streams. Because it sits below `InstanceClient`, tests exercise the real client, error mapping and parsing.
- In-memory fakes for every device store and platform service (`fake_credential_store.dart`, `fake_app_cache.dart`, `fake_chat_history_store.dart`, `fake_document_scanner.dart`, `fake_share_intake.dart`, `fake_app_lock.dart`, …).

### 15.3 Helpers

- `testContainer(...)` builds a `ProviderContainer` with all connection-relevant fakes installed and disposes it after the test — for controller/repository tests.
- `test_app.dart`, `app_shell.dart`, `archive_chat.dart` pump the real app or parts of it for widget tests.

Prefer tests through public behaviour (controllers, screens) with fakes at the seams over mocking internal classes.

---

## 16. Build, CI and release

### 16.1 Local

```sh
flutter pub get      # dependencies + l10n generation
flutter analyze
flutter test
flutter run
```

### 16.2 CI (`.github/workflows/ci.yml`)

On every push and pull request: Flutter 3.50.1 on Ubuntu → `pub get` → `analyze` → `test`.

### 16.3 Release (`.github/workflows/release.yml`)

Triggered by tags `v*`:

1. Verifies the four signing secrets (`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`).
2. Writes the keystore and `android/key.properties`.
3. Runs analyze + test, generates a CycloneDX SBOM, builds a universal release APK and a signed App Bundle (AAB) and checks that the AAB is not signed with the debug key.
4. Publishes a GitHub Release with `paperless-ai-<tag>-android.apk`, `paperless-ai-<tag>-android-playstore.aab` (for upload to Google Play), the SBOM and `SHA256SUMS.txt`, with build provenance attested for the APK and the AAB and auto-generated notes; tags containing `-` become pre-releases.

Without `android/key.properties`, local release builds fall back to the debug key. iOS builds are made locally in Xcode.

### 16.4 Versioning

`pubspec.yaml` `version: <semver>+<build>`; user-facing changes go under `## [Unreleased]` in [CHANGELOG.md](../CHANGELOG.md) (Keep a Changelog, SemVer).

---

## 17. Platform specifics

### 17.1 Android

- Package / application id `io.github.xxroxxerxx.paperless_ai`, `minSdk 26`, `targetSdk` from Flutter.
- `MainActivity` is a `FlutterFragmentActivity` (required by `local_auth`) and registers these method channels:
  - `paperless_ai/app_lock` → `hidePreview(bool)` toggles the recents screenshot (Android 13+) or `FLAG_SECURE` (Android 8–12).
  - `paperless_ai/camera` → `openSettings` opens the app's system settings page.
  - `paperless_ai/documents_provider_roots` → `publish(state)` hands the file picker its locations.
- Intent filters receive `SEND` / `SEND_MULTIPLE` for `application/pdf` and `image/*`.
- `allowBackup="false"`.

### 17.2 iOS

- Deployment target iOS 15.0.
- `AppDelegate.swift` registers:
  - `paperless_ai/backup` → `excludeFromBackup(path)` sets `isExcludedFromBackup` for the chat-history directory.
  - `paperless_ai/camera` → camera permission status/request/open settings.
  - `paperless_ai/file_locations` → `publish`, `changed`, `waiting` and `takeChanges` for the locations in the Files app; calls `archiveChanged` in Dart.
- `NSFaceIDUsageDescription`, camera and photo-library usage descriptions in `Info.plist`.
- **Share Extension:** source files are committed under `ios/ShareExtension/`, but the Xcode target must be added once on a Mac — see [ios-share-extension.md](ios-share-extension.md). App Group: `group.io.github.xxroxxerxx.paperlessAi`.

---

## 18. Working on the code

### 18.1 Adding a feature

1. Check the [glossary](../GLOSSARY.md) for the right terms and the [ADRs](adr/) for constraints.
2. Create `lib/features/<name>/data/` with a repository that takes `InstanceClient` and a provider returning `null` while disconnected.
3. If the function depends on a scope or Instance switch, add it to `Capabilities.derive` and gate the UI on it.
4. Add screens and controllers under `presentation/`; register routes in `AppRoutes` and the router.
5. Build the UI from `core/widgets/` wrappers following [design.md](design.md); add strings to the ARB files of all ten languages.
6. If a new device API is needed, add a seam (interface + provider) in `core/` and a fake in `test/support/`.
7. Extend `FakeInstance` for new endpoints and write tests through the controllers/screens.
8. Run `flutter analyze` and `flutter test`; add a CHANGELOG entry for user-facing changes.

### 18.2 Adding an API call

- Add a method to the feature repository that calls `getJson` / `postJson` / `getPage` / `getBinary` / `postMultipart` / `postEventStream`.
- Keep wire JSON out of the models ([ADR 0003](adr/0003-talk-to-paperless-ai-or-paperless-ngx-api.md)): read answers and write request bodies in functions of a `paperless_ai_*_json.dart` or `paperless_ngx_*_json.dart` file next to the repository (or in its stream parser), such as `parsePaperlessAiDocumentRow`. Models have no `tryParse` or `toJson` for the Instance's format. Small flat request bodies and unwrapping an envelope (`results`, `count`) may stay in the repository.
- Parse defensively: return `null` for an entry of an unexpected shape and throw `NotPaperlessAiError` when the whole answer is unusable.
- What the app stores on the device has a format of its own, defined where it is stored (such as `SavedChat.encode` / `decode`) and never shared with the parsing of answers. Files of earlier versions must stay readable; pin that with a test on a literal record.
- Map endpoint-specific error codes to specific `InstanceError`s inside the client only when the UI must react differently.

### 18.3 Issues and triage

Issues live in GitHub Issues (`gh` CLI); see [agents/issue-tracker.md](agents/issue-tracker.md) and the triage labels in [agents/triage-labels.md](agents/triage-labels.md).
