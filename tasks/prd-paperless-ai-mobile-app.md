# PRD: Paperless-AI Mobile App (unofficial community client)

Vocabulary follows [GLOSSARY.md](../GLOSSARY.md) (Instance, Built-in Archive, Companion Mode, Document, Library, Archive Chat, Document Chat, Source, Capabilities, Processing Status, API Key). Architecture decision: [ADR-0001](../docs/adr/0001-talk-only-to-paperless-ai-api.md).

## 1. Introduction / Overview

Paperless-AI (github.com/clusterzx/paperless-ai, v4.5.x, MIT) is a self-hosted document archive with AI features: tagging, search and "ask your archive" chat. It has a web UI and a JSON API, but no mobile client built for it. Existing Paperless-ngx apps do not offer its chat. This project is a free, open-source iOS and Android app, built with Flutter, that connects to a user's own Instance to browse and search Documents, chat with them, and upload new ones.

The app is published for the community in the App Store and Google Play, with F-Droid as a later third channel. It is an independent client, not an official product.

## 2. Goals

- Let a user connect to their own Instance in under two minutes using only a URL and an API Key.
- Browse, search, filter and read Documents on a phone or tablet.
- Offer both Archive Chat and Document Chat with streamed answers and tappable Sources.
- Upload Documents by camera scan, by the share sheet and by file picker, and show their Processing Status.
- Work with both archive modes through the same API, hiding what the Instance does not support.
- Be trustworthy for privacy-minded self-hosters: no telemetry, no third-party services, credentials stored securely.
- Ship in German and English from the first release.

## 3. Platform and Technical Decisions (settled)

- Flutter, one codebase for iOS (minimum 15) and Android (minimum 8 / API 26). Phone and tablet, light and dark mode.
- State management Riverpod, navigation go_router, HTTP client dio, feature-first folder structure.
- Hand-written, typed API client. The OpenAPI spec of an Instance (probably at `/api-docs/json`, not yet verified) is used as a reference and for contract tests, not for code generation.
- Online only. Small cache for thumbnails and recently opened PDFs. No offline sync.
- Design language: Material 3 Expressive on both platforms, implemented through our own theme layer on top of Flutter's Material 3. Community Expressive packages may be used per component and must stay replaceable.
- Code written from scratch. No code is copied from Paperless Mobile (GPL-3.0).
- Licence: MIT (same as Paperless-AI). Public repository.
- Core logic is built test-first (API client, SSE parser, Capability detection, upload flow). Contract tests run against a real Instance. CI on GitHub Actions.

## 4. User Stories

For UI stories, "verified on device" means: run on the iOS simulator and the Android emulator, check the behaviour by hand, and attach screenshots in light and dark mode. The browser-based check of the PRD template does not apply to a Flutter app.

### Phase A: Foundation

#### US-001: Project scaffold
**Description:** As a developer, I need a Flutter project with the agreed structure so features can be built in a consistent way.

**Acceptance Criteria:**
- [ ] Flutter project builds and starts on iOS and Android with minimum versions iOS 15 and Android 8
- [ ] Riverpod, go_router and dio are set up; folder structure is feature-first
- [ ] Localisation with ARB files for German and English; no hard-coded user-visible strings
- [ ] MIT `LICENSE` file, `README` with project purpose and "unofficial" notice
- [ ] GitHub Actions run `flutter analyze` and `flutter test` on every push
- [ ] Analyzer and tests pass

#### US-002: Expressive theme layer
**Description:** As a user, I want a modern, consistent look in light and dark mode.

**Acceptance Criteria:**
- [ ] One theme layer holds colours, shape scale, typography and motion tokens in a single place
- [ ] Light, dark and system mode work
- [ ] Any third-party Expressive component is wrapped by our own widget so it can be swapped
- [ ] A sample screen shows buttons, cards, list items and navigation bar in both modes
- [ ] Analyzer passes
- [ ] Verified on device

#### US-003: Instance API client core
**Description:** As a developer, I need a typed API client that handles authentication, errors and HTTPS so every feature uses one tested path.

**Acceptance Criteria:**
- [ ] Sends the API Key in the `x-api-key` header on every request
- [ ] Rejects plain `http://` Instance URLs (v1: HTTPS only)
- [ ] Maps responses to typed errors: unauthorised, forbidden / missing scope, rate limited (429 with `Retry-After`), not found, conflict, server error, network unreachable, timeout
- [ ] Handles cursor pagination (`nextCursor`)
- [ ] Unit tests cover each error mapping using a fake HTTP layer
- [ ] Analyzer and tests pass

#### US-004: Secure credential storage
**Description:** As a user, I want my API Key stored safely so that nobody else can read it from my device.

**Acceptance Criteria:**
- [ ] Instance URL and API Key are stored in iOS Keychain / Android Keystore
- [ ] The key is never written to logs, crash output or the plain-text cache
- [ ] "Disconnect" deletes the credentials and the cache
- [ ] Analyzer and tests pass

#### US-005: Connect to an Instance (onboarding)
**Description:** As a new user, I want to connect the app to my Instance in three steps so that I can start using it.

**Acceptance Criteria:**
- [ ] Step 1: enter the Instance URL; step 2: paste the API Key; step 3: connection check
- [ ] The check reads the archive mode and the Capabilities of the key
- [ ] Clear, translated messages for: invalid URL, host unreachable, certificate error, HTTP instead of HTTPS, invalid or expired key, missing read permission, Instance is not Paperless-AI v4 or newer
- [ ] On success the app opens the Document list
- [ ] No QR code scanning in v1
- [ ] Analyzer and tests pass
- [ ] Verified on device

#### US-006: Capability detection
**Description:** As a user, I want the app to show only what my Instance and key allow, so I never hit dead ends.

**Acceptance Criteria:**
- [ ] A single Capabilities model is derived from archive mode and the scopes of the API Key (read, chat, upload and others)
- [ ] Chat tab is hidden or disabled with an explanation when the key lacks the chat scope or RAG is disabled on the Instance (HTTP 409)
- [ ] Upload is hidden or disabled with an explanation when the key lacks the upload scope
- [ ] Library controls appear only when the Instance has Libraries
- [ ] Capabilities are re-checked on app start and after a permission error
- [ ] Unit tests cover Built-in Archive and Companion Mode combinations
- [ ] Analyzer and tests pass

### Phase B: Browse, search and read

#### US-007: Document list
**Description:** As a user, I want to see my Documents in a list so that I can find and open them.

**Acceptance Criteria:**
- [ ] Shows title, thumbnail, date, correspondent and tags per row, based on `GET /api/documents`
- [ ] Infinite scrolling using `nextCursor`
- [ ] Pull to refresh
- [ ] Sorting by created, added and title, ascending and descending
- [ ] Empty, loading and error states
- [ ] Analyzer and tests pass
- [ ] Verified on device

#### US-008: Authenticated thumbnails and cache
**Description:** As a user, I want thumbnails to load quickly without leaking my key.

**Acceptance Criteria:**
- [ ] Thumbnails and files are fetched with the API Key header (no key in URLs)
- [ ] Thumbnails are cached on disk with a size limit (default 500 MB, adjustable in settings)
- [ ] Cache is cleared on disconnect
- [ ] Analyzer and tests pass

#### US-009: Search and filters
**Description:** As a user, I want to search and filter Documents so that I can find what I need.

**Acceptance Criteria:**
- [ ] One search field uses the `q` parameter of `GET /api/documents`
- [ ] Filters: tags (any, all, none), correspondent, document type, created and added date range
- [ ] Filter options come from `/api/documents/facets` or `/api/metadata` and show counts where available
- [ ] Highlighted snippets (`<mark>`) are rendered as emphasis, never as raw HTML
- [ ] A filter chip row shows active filters and lets the user remove each one
- [ ] Analyzer and tests pass
- [ ] Verified on device

#### US-010: Semantic search mode
**Description:** As a user, I want a meaning-based search so that I can find Documents without knowing exact words.

**Acceptance Criteria:**
- [ ] A toggle in the search field switches to `POST /api/rag/search`
- [ ] Results show title, snippet and score-based order; tapping opens the Document
- [ ] The toggle is hidden when Capabilities do not allow it
- [ ] Analyzer and tests pass
- [ ] Verified on device

#### US-011: Document detail and PDF viewer
**Description:** As a user, I want to open a Document and read it on my phone.

**Acceptance Criteria:**
- [ ] Detail screen shows metadata (read-only): title, dates, correspondent, type, tags, page count, Processing Status
- [ ] The file is downloaded with the auth header and shown in an in-app PDF viewer (zoom, page navigation)
- [ ] Images are shown in an image viewer
- [ ] The recently opened file is cached within the cache limit
- [ ] Share and "open in other app" actions
- [ ] Analyzer and tests pass
- [ ] Verified on device

#### US-012: Library scope
**Description:** As a user with several Libraries, I want to choose which Library I browse.

**Acceptance Criteria:**
- [ ] Default scope is "all readable Libraries"
- [ ] A Library filter in the list limits results via the `library` parameter
- [ ] Hidden entirely in Companion Mode
- [ ] Analyzer and tests pass
- [ ] Verified on device

### Phase C: Chat

#### US-013: Chat stream parser
**Description:** As a developer, I need a tested parser for the server-sent events of the chat endpoints.

**Acceptance Criteria:**
- [ ] Parses `data: <JSON>` events and ignores `: ping` comments
- [ ] Handles event types `sources`, `status`, `delta`, `done` and `error`
- [ ] Handles events split across network chunks and a stream that ends without `done`
- [ ] Supports cancelling a running stream
- [ ] Unit tests cover chunk splits, errors, the missing `done` event and cancellation
- [ ] Analyzer and tests pass

#### US-014: Archive Chat
**Description:** As a user, I want to ask questions across my whole archive and get an answer with cited Sources.

**Acceptance Criteria:**
- [ ] Sends `question`, `history` (max 50 messages) and optional filters to `POST /api/rag/chat`
- [ ] Answer text appears word by word as `delta` events arrive; a stop button cancels it
- [ ] `status` events are shown as a transient progress line
- [ ] `[n]` markers in the answer link to the matching Source
- [ ] Sources are listed under the answer with title, correspondent, date and snippet
- [ ] Filters for date range, correspondent and document type use the values from `/api/rag/filters`
- [ ] Errors (RAG disabled, AI provider missing, rate limit, network) are shown in the conversation with a retry action
- [ ] Analyzer and tests pass
- [ ] Verified on device

#### US-015: Open a Source
**Description:** As a user, I want to tap a Source to read the Document behind the answer.

**Acceptance Criteria:**
- [ ] Tapping a Source opens the Document detail screen of the `documentId`
- [ ] Back navigation returns to the same position in the conversation
- [ ] A Document the user can no longer read shows a clear "not available" message
- [ ] Analyzer and tests pass
- [ ] Verified on device

#### US-016: Document Chat
**Description:** As a user, I want to chat about a single Document I am reading.

**Acceptance Criteria:**
- [ ] The Document detail screen has an "Ask about this document" action
- [ ] Uses `POST /api/chat/document/:id` with the same streaming behaviour as US-014
- [ ] Conversation history is kept per Document
- [ ] Analyzer and tests pass
- [ ] Verified on device

#### US-017: Local chat history
**Description:** As a user, I want my chats to be kept on the device so that I can return to them.

**Acceptance Criteria:**
- [ ] Conversations are stored locally only and are never sent anywhere except as the `history` of the next question
- [ ] List of past Archive Chats and Document Chats; delete one or all
- [ ] Chat history is deleted on disconnect
- [ ] Analyzer and tests pass
- [ ] Verified on device

### Phase D: Upload

#### US-018: Camera scan
**Description:** As a user, I want to scan paper with my camera and upload it as a Document.

**Acceptance Criteria:**
- [ ] Camera scan with edge detection and perspective correction
- [ ] Multiple pages in one scan, with reorder, delete and retake
- [ ] Pages are combined into one PDF on the device
- [ ] Camera permission request explains why it is needed; denial shows a path to settings
- [ ] Analyzer and tests pass
- [ ] Verified on device

#### US-019: Share sheet and file picker import
**Description:** As a user, I want to send files to Paperless-AI from other apps or from my files.

**Acceptance Criteria:**
- [ ] The app appears in the iOS share sheet and the Android share menu for PDFs and images
- [ ] A file picker in the app lets the user choose PDFs and images
- [ ] Several files in one go are supported
- [ ] Shared content opens the same upload screen as a scan
- [ ] Analyzer and tests pass
- [ ] Verified on device

#### US-020: Upload and Processing Status
**Description:** As a user, I want to upload and see when my Document is ready.

**Acceptance Criteria:**
- [ ] Upload screen with optional title, date, tags, correspondent and document type, and a target Library when Libraries exist
- [ ] Uses `POST /api/documents/upload` (multipart, `file`) with an `Idempotency-Key` header so a retry never creates a duplicate
- [ ] Upload progress per file; failed files can be retried individually
- [ ] Per-file result is shown: stored, duplicate, rejected, failed, forwarded
- [ ] Built-in Archive: while the app is in the foreground, polls `GET /api/documents/:id` until Processing Status is processed, failed or skipped, then offers to open the Document
- [ ] If the app was in the background, status is checked on the next open
- [ ] Companion Mode: shows "sent to your archive, processing continues on the server" because no Document id is returned
- [ ] Hidden when the Capabilities have no upload permission
- [ ] Unit tests cover each result type and polling end conditions
- [ ] Analyzer and tests pass
- [ ] Verified on device

### Phase E: Settings, privacy and tablets

#### US-021: Settings
**Description:** As a user, I want to manage language, cache and connection.

**Acceptance Criteria:**
- [ ] Language: system default, German, English
- [ ] Theme: system, light, dark
- [ ] Cache: show size, set limit, clear now
- [ ] Connection: show Instance URL, archive mode, key scopes and expiry if known; disconnect
- [ ] About: version, source repository, licence, "unofficial client" notice
- [ ] Analyzer and tests pass
- [ ] Verified on device

#### US-022: App lock
**Description:** As a user, I want to protect my documents with Face ID, fingerprint or device PIN.

**Acceptance Criteria:**
- [ ] Optional, off by default
- [ ] When on, the app asks for authentication on start and after being in the background for a configurable time
- [ ] The app switcher preview hides content while locked
- [ ] Falls back to device PIN when biometrics are unavailable
- [ ] Analyzer and tests pass
- [ ] Verified on device

#### US-023: Tablet layout
**Description:** As a tablet user, I want a master-detail layout so that I can use the larger screen.

**Acceptance Criteria:**
- [ ] On wide screens the Document list and the detail view appear side by side
- [ ] On phones the layout stays single-pane
- [ ] Rotation does not lose the selected Document or scroll position
- [ ] Analyzer and tests pass
- [ ] Verified on device

#### US-024: Companion Mode behaviour
**Description:** As a user who runs Paperless-AI on top of Paperless-ngx, I want the app to work for me.

**Acceptance Criteria:**
- [ ] Connection check recognises Companion Mode
- [ ] Browsing, search, thumbnails, files, Archive Chat and Document Chat work
- [ ] Library UI, upload status tracking and other Built-in-only features are hidden
- [ ] Cursors that are page-based are handled without errors
- [ ] Verified against the Companion Mode test setup (US-025)
- [ ] Analyzer and tests pass

### Phase F: Quality and release

#### US-025: Test environment and contract tests
**Description:** As a developer, I need repeatable tests against real Instances.

**Acceptance Criteria:**
- [ ] `dev/` holds a Docker Compose setup for a Paperless-AI Instance in Built-in Archive mode and another with Paperless-ngx in Companion Mode, with sample Documents
- [ ] Contract tests cover: documents list and detail, file and thumbnail, metadata, facets, rag filters, upload, status polling, chat stream
- [ ] Tests can be run locally and against the maintainer's Instance via environment variables
- [ ] Contract tests run in CI where feasible
- [ ] Analyzer and tests pass

#### US-026: Release preparation
**Description:** As the maintainer, I need what the stores require.

**Acceptance Criteria:**
- [ ] App name, bundle id and package id decided; name clearly marks the app as unofficial
- [ ] Privacy policy states that data goes only to the user's own Instance and that there is no telemetry
- [ ] Store listings in German and English with screenshots in light and dark mode
- [ ] Release builds signed for App Store and Google Play
- [ ] Dependencies are checked for F-Droid compatibility (no proprietary services) and the result is recorded
- [ ] Analyzer and tests pass

## 5. Functional Requirements

- FR-1: The app connects to exactly one Instance in v1, identified by an HTTPS URL, and authenticates with an API Key.
- FR-2: The app stores credentials only in the platform secure storage.
- FR-3: On connect the app determines archive mode and Capabilities and exposes them as one model to the whole app.
- FR-4: The app hides or disables every function that Capabilities do not allow and explains why.
- FR-5: The app lists, searches, filters and sorts Documents using the Instance's `/api/documents` endpoints with cursor pagination.
- FR-6: The app shows a Document's metadata read-only and displays its PDF or image file.
- FR-7: The app provides keyword search and a switchable semantic search.
- FR-8: The app provides Archive Chat and Document Chat with streamed answers, cancellation and Sources that open the Document.
- FR-9: The app stores chat history on the device only.
- FR-10: The app uploads Documents from camera scan, share sheet and file picker, with idempotent retries.
- FR-11: In Built-in Archive mode the app tracks Processing Status of an upload while in the foreground.
- FR-12: Every request to the Instance uses HTTPS and sends the API Key in a header, never in the URL.
- FR-13: The app contains no analytics, advertising, crash-reporting services or other third-party network calls.
- FR-14: The app offers an optional biometric or device-credential lock.
- FR-15: The cache is size-limited, user-clearable and deleted on disconnect.
- FR-16: The user interface is available in German and English, and supports light, dark and system themes.
- FR-17: The app works on phones and tablets, with master-detail on wide screens.

## 6. Non-Goals (Out of Scope for v1)

- Editing or deleting Documents, tags, correspondents or other metadata (planned for v2; needs write, delete and metadata scopes).
- AI tag suggestions review (analyze / apply) and processing history with undo.
- Push notifications or background processing alerts.
- Offline mode, sync or downloads for offline reading.
- Several Instances or accounts, login with username and password, 2FA and OIDC / SSO.
- QR-code login (not verified that Paperless-AI offers it).
- Plain HTTP connections, custom HTTP headers and self-signed-certificate opt-in (HTTPS only for v1; may follow if the community needs them).
- Direct connection to Paperless-ngx (see ADR-0001), the `/ngx` compatibility API, WebDAV, mail intake, trash, versions, user and Library administration.
- Syncing chat history to the server.
- Apple Watch, Android widgets, desktop and web builds.

## 7. Design Considerations

- Material 3 Expressive look through our own theme layer: expressive shape scale, larger type, spring-style motion, used with restraint so the app stays a calm document tool.
- Bottom navigation: Documents, Chat, Add, Settings.
- Respect platform conventions where cheap (back gesture, share sheet, system fonts scaling). Accessibility: dynamic type, screen reader labels, sufficient contrast, reduced-motion setting.
- Never render server-provided HTML; convert highlight marks to styled text.

## 8. Technical Considerations

- Instance API reference: each Instance serves Swagger at `/api-docs`. Thumbnail and legacy routes are hidden from the spec, so the client follows the source behaviour documented in the research notes below.
- Chat endpoints return `text/event-stream`; events are `data: <JSON>\n\n` with a `: ping` every 15 s and no `[DONE]` sentinel. The stream ends when the server closes it.
- Upload is asynchronous on the server. There is no task-polling endpoint. Status comes from `GET /api/documents/:id` (`status`). `GET /api/events` (SSE) exists but is not used in v1 because mobile connections drop in the background.
- API keys may be limited by scope, Library, expiry and rate limit. The client must handle 429 with `Retry-After`.
- v4.5 is partly AI-written according to its README, and the API may change. Contract tests are the early-warning system. The app should state the minimum supported Paperless-AI version.
- Flutter packages for scanning, PDF viewing, share intents and Expressive components are chosen at implementation time. They must be maintained, work on both platforms and be compatible with an MIT-licensed open-source app (and F-Droid, if possible).
- No code is taken from GPL-licensed projects.

## 9. Success Metrics

- A new user reaches a working connection in under two minutes with an Instance and key at hand.
- Archive Chat shows the first streamed text within the Instance's own latency, with no extra buffering by the app.
- Upload of a scanned PDF succeeds in at most three taps after scanning.
- Zero outbound network connections other than to the user's Instance (verified with a traffic capture before each release).
- Core logic (API client, SSE parser, Capabilities, upload flow) has automated tests that run in CI.
- Both Store submissions pass review; the repository gains outside users and issue reports within the first months.

## 10. Open Questions

- App name, bundle id and package id (working title: "Paperless AI Mobile (unofficial)").
- Which Flutter version and which Expressive component package(s) to use. The state of official Expressive support in Flutter needs rechecking at the start of implementation.
- Does the Instance really serve its OpenAPI JSON at `/api-docs/json`? To be tested against the maintainer's Instance.
- Does Paperless-AI offer any QR-code or deep-link flow for API keys that the app could use later?
- Minimum supported Paperless-AI version, and how the app detects it.
- Whether to inform the Paperless-AI maintainer when the app is public (intended, not a dependency).
- Behaviour when an API Key is limited to Libraries and the user uploads without a target Library.
