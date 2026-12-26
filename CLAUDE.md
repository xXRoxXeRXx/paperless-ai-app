## Agent skills

### Issue tracker

Issues and specs live in GitHub Issues of xXRoxXeRXx/paperless-ai-app (via the `gh` CLI). See `docs/agents/issue-tracker.md`.

### Triage labels

Default vocabulary: needs-triage, needs-info, ready-for-agent, ready-for-human, wontfix. See `docs/agents/triage-labels.md`.

### Design

UI work (screens, widgets, theme): read `docs/design.md` first.

### Domain docs

Single-context: one root `GLOSSARY.md` and `docs/adr/`. See `docs/agents/domain.md`.

## Git Commits

Use Conventional Commits: `<type>(<scope>): <description>` (feat, fix, refactor, perf, style, test, docs, build, ops, chore).
Imperative lowercase present tense, no trailing period (e.g. `fix(api): validate migration ownership`). Breaking: `!` before `:` with footer.

## Project overview

Unofficial Flutter mobile client (iOS and Android) for Paperless-AI. State management: Riverpod; routing: go_router; HTTP: dio.

- `lib/app/`: app shell, routing, bundled licences
- `lib/core/`: shared infrastructure (`instance/` for all server traffic, `theme/`, `widgets/`)
- `lib/features/`: feature modules
- `lib/l10n/`: ARB files; generated code goes to `lib/l10n/generated/` (do not edit)
- `test/`: mirrors `lib/` (plus `platform/` and `support/`)
- `tool/readme_screenshots/`: renders the README screenshots (see its README)

## Commands

```sh
flutter pub get      # fetch deps and generate l10n
flutter analyze      # must pass cleanly
flutter test         # must pass cleanly
dart format .        # format before committing
```

## Conventions

- Use the terms from `GLOSSARY.md` in code, UI copy, issues and PRs.
- Read `docs/adr/` before changing core boundaries. All server traffic goes through `lib/core/instance/` and only to the Paperless-AI API or the Paperless-ngx API of the active Account's Instance (ADR 0003).
- Work that waits for the Instance and then changes state or local data goes through `AccountWork` (`lib/core/connection/account_work.dart`), so a late result never lands in an Account switched to.
- Reuse the theme tokens and wrappers in `lib/core/theme/` and `lib/core/widgets/`.
- No hard-coded user-visible strings: add keys to all ARB files in `lib/l10n/` following the terminology table in `docs/translations.md`, then run `flutter pub get`.
- Lints come from `flutter_lints` (`analysis_options.yaml`); do not suppress them without a reason.
- Add or update unit/widget tests for every change.
- Keep contributions MIT-compatible; never copy code from GPL projects.

## Pull requests

- One bug fix or feature per PR; follow `.github/PULL_REQUEST_TEMPLATE.md` and `CONTRIBUTING.md`.
- User-facing changes get a note under `## [Unreleased]` in `CHANGELOG.md`.

## Don't

- Don't commit secrets, API keys or tokens (see `SECURITY.md`).
- Don't edit generated files or `build/`.
- Don't push to `main` or force-push without asking.
