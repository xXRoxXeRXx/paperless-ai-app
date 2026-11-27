# Design

The app follows **native Material 3** (see [ADR 0002](adr/0002-native-material-3.md)): start from the Material 3 component and its theme defaults, and add only what the spec leaves to the app (brand, accent, wording). The values live in `lib/core/theme/app_tokens.dart` and `ink_tokens.dart`; the theme is built once in `app_theme.dart`. This page holds the rules and patterns those files cannot show.

## Where Material 3 values come from

m3.material.io renders with JavaScript and cannot be read by a fetch. Take values from the Jetpack Compose Material 3 sources, which implement the same spec as generated tokens: `androidx/androidx`, `compose/material3/material3/src/commonMain/kotlin/androidx/compose/material3/tokens/*.kt` (for example `ListTokens.kt`, `SearchBarTokens.kt`, `FabMenuBaselineTokens.kt`; `MeasurementTokens.kt` resolves `Space*` names to dp). Put a value into a token in `app_tokens.dart` with a doc comment naming its use, then use the token.

## Foundations

- **Colour.** The neutral Ink palette plus five accents (iris, ocean, emerald, amber, rose) are mapped onto `ColorScheme` roles: the accent is `primary`, its soft tint `primaryContainer`. New code reads `Theme.of(context).colorScheme` roles; `context.ink` covers what the roles lack.
- **Type.** Bundled Roboto and Roboto Mono (`assets/fonts`, OFL), bundled so devices whose maker swaps the system font still show Roboto. The Material 3 type scale is used unchanged; emphasis is Roboto Medium (`AppTypeTokens.emphasis`). Technical values (URLs, versions, keys) are set in Roboto Mono.
- **App bars.** Every app bar titles in `headlineSmall` (set once in the app bar theme).
- **Wrappers.** Feature code uses the wrappers in `lib/core/widgets/` (`AppListItem`, `AppSearchField`, `AppActionChip`, …), never the Material widget directly; extend the wrapper when a screen needs more.

## Patterns

### Lists

- Short lists are an `AppSegmentedList`: every row on its own surface, 2dp apart, 16dp corners at the group's outer ends and 4dp between rows. Lazy, paged lists wrap each built row the same way with `appListSegment(index:, count:, child:)`.
- Pages with lists have 16dp side padding (`listPagePadding`, `AppSpacingTokens.md`).
- Rows are `AppListItem`s on the Material 3 row sizes:
  - **Two-line** (recent items, past chats): `singleLine: true`, title then date or kind, each ending in an ellipsis.
  - **Three-line** (Documents, semantic results, via `DocumentListRow`): correspondent as `overline`, one-line title, tag names or the search snippet as supporting text (two lines), date as `trailingText` at the end of the first line so the lines below run to the edge.
- Leading Document thumbnails are 56dp squares (`DocumentThumbnail.listImage`), vertically centred.
- Leading icons in settings-like lists sit in a tonal circle (`leadingIconTone`, `AppTonalIcon`), like Android's Settings app. One tone per group; `error` for destructive rows.
- Lists carry no pills or chips inside rows; details such as tag colours belong on the detail screen.
- Where a group of rows needs a title (filter sheets, forms), it is an `AppSectionHeading`: the Material 3 list subheader, `titleSmall` in `primary`, inset 16dp. Settings-like screens use none.

### Settings-like screens

Groups of rows, no section headings, one `AppSegmentedList` per group with vertical space between groups. Every action is a row in its group: no free-standing buttons or cards. Detail that only some users need moves to a sub-page reached by one row (for example the Instance page).

### Search

`AppSearchField` is Material's `SearchBar`: a 56dp pill on `surfaceContainerHigh`, flat (elevation 0). On the Overview it sits in the app bar's `bottom`, below the brand.

### Primary create action

The Overview's Speed-Dial is a Material 3 FAB menu: the theme FAB morphs into a round `primary` close button, items are flat `primaryContainer` pills (icon and label in one container) above it. No scrim; a tap outside closes it.

### Chat

Questions are `primaryContainer` bubbles; answers are plain full-width text under a small AI mark, with no frame. Sources are `AppActionChip`s that open the source preview. A failure is an inline row with "Try again". The message field (`AppMessageField`) is the same flat pill as the search bar. An empty chat shows a greeting-style header and its starter prompts as a segmented list.

### Whole-area states

Empty, not available, failed and first-load states that fill a screen or pane are an `AppStateView`: a plain 48dp icon (`AppSizeTokens.stateIcon`) in `onSurfaceVariant` (`error` for `AppStateView.error`), the title in `headlineSmall`, an optional short label such as "Not available" in `labelLarge`, the message in `bodyMedium` `onSurfaceVariant`, and the action as a tonal button. No frame, no pill. `AppStateView.loading` is a centred progress indicator.

States inside a page of other content are rows instead, as on the Instance page: `CapabilitiesStateView` shows a "checking" row, or the failure as an `error`-toned row followed by a "Check again" row, in an `AppSegmentedList`.

### Deleting from a list

Swipe the row away, then offer Undo in a SnackBar. Add a screen-reader action too, since swiping is not accessible.

## Not yet migrated

These still carry the older Ink look (hairline cards and frames, pills) and move to the patterns above when the screen is next touched:

- `AppCard`, `AppFrame`, `AppPill`: legacy wrappers, kept only for the screens below; new code does not use them.
- Screens: Start, Connect, Upload, Scan review, Document detail, the filter sheets.
- The "AI search" pill in the Documents search header (`documents_search_header.dart`).
