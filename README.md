# Paperless-AI Mobile App

An **unofficial community client** for Paperless-AI on iOS and Android. It lets you browse, search, upload and chat with the documents held in your own self-hosted Paperless-AI Instance.

> This app is not made, endorsed or supported by the Paperless-AI project. Please report problems with the app here, not to the Paperless-AI maintainers.

## Status

Early development. The app currently starts, shows a themed start screen in German or English and supports light, dark and system theme. Connecting to an Instance is the next step.

## Requirements

- iOS 15 or later, Android 8.0 (API 26) or later
- A Paperless-AI Instance (v4 or later) reachable over HTTPS and an API Key issued by it

## Development

Requires Flutter 3.47 (stable).

```sh
flutter pub get      # also generates the translations
flutter analyze
flutter test
flutter run
```

Project layout:

- `lib/app/` - root widget and router
- `lib/core/theme/` - the single theme layer (design tokens, light/dark themes, theme mode)
- `lib/core/widgets/` - our own wrappers around UI components; features use these
- `lib/features/<feature>/` - one folder per feature
- `lib/l10n/` - translations (`app_en.arb`, `app_de.arb`); no user-visible text is hard-coded

Domain vocabulary is defined in [GLOSSARY.md](GLOSSARY.md), architecture decisions in [docs/adr/](docs/adr/).

## Licence

[MIT](LICENSE). The code is written from scratch; nothing is copied from GPL-licensed projects.
