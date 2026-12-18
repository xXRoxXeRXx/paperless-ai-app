# Contributing

Thanks for your interest in contributing to the Paperless-AI Mobile App!

## Getting Started

1. Install **Flutter 3.50** (stable).
2. Fork and clone the repository.
3. Fetch dependencies and generate localization files:
   ```sh
   flutter pub get
   ```
4. Verify everything passes before making changes:
   ```sh
   flutter analyze
   flutter test
   ```

## Conventions

- **Domain vocabulary**: Use the terms defined in [GLOSSARY.md](GLOSSARY.md) in code, UI copy, and issue/PR descriptions.
- **Architecture**: Review [docs/adr/](docs/adr/) before changing core boundaries (for example, all server traffic goes through `lib/core/instance/`).
- **UI & Theme**: Read [docs/design.md](docs/design.md) and reuse the shared theme tokens and wrappers in `lib/core/theme/` and `lib/core/widgets/`.
- **Localization**: Do not hard-code user-visible strings. Add keys to all ARB files in `lib/l10n/` following the terminology table in [docs/translations.md](docs/translations.md), then run `flutter pub get`.
- **Licensing**: Keep all contributions original and compatible with the [MIT License](LICENSE). Do not copy code from GPL-licensed projects.

## Pull Requests

- Keep PRs focused on a single bug fix or feature.
- Add or update unit/widget tests for your changes.
- Make sure `flutter analyze` and `flutter test` pass cleanly.
- If your change is user-facing, add a short note under `## [Unreleased]` in [CHANGELOG.md](CHANGELOG.md).
