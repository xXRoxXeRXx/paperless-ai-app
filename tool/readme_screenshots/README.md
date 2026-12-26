# README screenshots

Renders the screenshots in `docs/assets/` (`dashboard`, `documents`,
`document_viewer`, `chat`, `calendar` and `showcase`) from the real app UI in a
Flutter test, with the fake Instance from `test/support/`. All data is made up.
No device or emulator is needed.

Needs Python 3 with `pip install pymupdf pillow`, and `flutter` on the `PATH`.
Run from the repository root:

```sh
python tool/readme_screenshots/make_documents.py
flutter test tool/readme_screenshots/screenshots_test.dart
python tool/readme_screenshots/compose.py
```

1. `make_documents.py` writes the demo letters as PDFs and thumbnails.
2. `screenshots_test.dart` renders each screen. The demo documents, dates and
   chat answer are set here; keep them in step with the letters.
3. `compose.py` adds the status bar and overwrites the images in
   `docs/assets/`.

Files in between go to `build/readme_screenshots/`. `flutter test` without a
path does not run this one. Look at the images before you commit them.
