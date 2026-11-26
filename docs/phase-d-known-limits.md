# Phase D: known limits and checks left for a device

Upload, share menu and camera scan (issues #20, #21, #22) are covered by tests against the fake Instance and fake device seams only. What those cannot show is listed here.

## Not yet verified on a device

None of the three has run on a real phone yet.

- **Upload (#20):** against a real Paperless-AI 4.5 Instance, in the Built-in Archive (with and without Libraries) and in Companion Mode. Check progress, every result (stored, duplicate, rejected, failed, forwarded), a retry after switching to airplane mode mid-upload, and the Processing Status until processed.
- **Share menu (#21):** Android and iOS, cold start and running app; see the checklist in [ios-share-extension.md](ios-share-extension.md). The iOS Share Extension target still has to be added in Xcode.
- **Camera scan (#22):** both platforms (simulators have no camera): edge detection, retake, the permission explanation, denial and the way to the system settings.

## Assumptions about the Instance

These follow the API description, not observed answers. Check them on a real Instance and adjust `lib/features/upload/data/upload_repository.dart` if they differ.

- `POST /api/documents/upload` answers `{"results": [...]}` with one entry per file: `status` (`stored`, `duplicate`, `rejected`, `failed`, `forwarded`), plus `documentId` (or `document_id`) and `error` (or `reason`) where they apply.
- A retry with the same `Idempotency-Key` stores nothing and answers `duplicate` with the `documentId` of the Document the earlier attempt stored. After a lost answer (no answer at all: connection dropped or timed out), the app takes such a duplicate as its own upload and follows its Processing Status. After an error answer (any HTTP status) nothing was stored, so a duplicate on the retry stays a duplicate. If the Instance instead repeats `stored`, that works too.
- An upload without `library` in a Built-in Archive with Libraries goes to the Instance's default Library. The form preselects "Default" for this reason.

## Behaviour to be aware of

- The Processing Status is checked only while the app is in the foreground. There is no background fetch and no notification. Documents still processing are kept on the device (shared preferences) and checked again on the next start; Home shows how many are processing or that they finished.
- After three failed status checks in a row (with growing pauses between them), the app stops checking that file and offers Try again.
- On Android the scanner runs in Google Play services, which asks for the camera itself and never reports a denial to the app, so the app's own explanation and settings path show on iOS only. "Open settings" still opens the app's page in the Android settings should a denial ever be reported.
- A share that holds files, none of them a PDF or image, is explained with a short message. Shares of plain text or links never reach the app: the Android intent filters and the iOS activation rule offer the app only for PDFs and images.

## Missing translations

- `NSCameraUsageDescription` and `NSPhotoLibraryUsageDescription` in `ios/Runner/Info.plist` are English only. German texts need an `InfoPlist.strings` variant group (de), which is added in Xcode.
