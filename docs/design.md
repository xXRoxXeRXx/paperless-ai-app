# Design

The app follows **native Material 3** (see [ADR 0002](adr/0002-native-material-3.md)): start from the Material 3 component and its theme defaults, and add only what the spec leaves to the app (brand, accent, wording). There are no deliberate deviations: every size, shape, colour role and type style a component has comes from the Material 3 tokens; where Flutter's default differs from the tokens, the theme or the wrapper sets the token value. The values live in `lib/core/theme/app_tokens.dart` and `accent_tokens.dart`; the theme is built once in `app_theme.dart`. This page holds the rules and patterns those files cannot show.

## Where Material 3 values come from

m3.material.io renders with JavaScript and cannot be read by a fetch. Take values from the Jetpack Compose Material 3 sources, which implement the same spec as generated tokens: `androidx/androidx`, `compose/material3/material3/src/commonMain/kotlin/androidx/compose/material3/tokens/*.kt` (for example `ListTokens.kt`, `SearchBarTokens.kt`, `FabMenuBaselineTokens.kt`, `StandardMenuTokens.kt`; `MeasurementTokens.kt` resolves `Space*` names to dp). Put a value into a token in `app_tokens.dart` with a doc comment naming its use and the Compose token it comes from, then use the token. When a component token and Compose's own sample disagree, follow the sample and name it (the one case: segmented list items, see Lists).

## Foundations

- **Colour.** Full Material 3 tonal colour system (`ColorScheme.fromSeed` with `DynamicSchemeVariant.tonalSpot`). The default accent is **System** (`AppAccent.system`), which extracts the device's dynamic seed colour via `dynamic_color` on Android 12+ (and desktop OS accent colours) and falls back to Iris (`#5B3FF3`) where the platform has none (iOS, Android < 12). Five fixed seed presets (iris, ocean, emerald, amber, rose) tint the entire theme the same way. Surfaces are the Material 3 roles in both modes: pages (the scaffold and the app bar) on `surface`, segmented list items on `surfaceContainer`, filled cards on `surfaceContainerHighest`, the navigation bar on `surfaceContainer`, bottom sheets on `surfaceContainerLow` and dialogs on `surfaceContainerHigh`. Selection is `secondaryContainer` with `onSecondaryContainer` content wherever Material 3 defines it (navigation indicator, segmented button, selected list item and card). All widgets read `Theme.of(context).colorScheme` roles; the AI mark gradient derives from `primary` → `tertiary`.
- **Shape.** The Material 3 (Expressive) shape scale, named as Compose `ShapeTokens` names it (`AppShapeTokens`): extraSmall 4, small 8, medium 12, large 16, extraLarge 28, full. Components take the step their tokens name: cards medium; FAB, menus, segmented lists and selected list items large; dialogs extraLarge; buttons, search bars and the navigation indicator full.
- **Type.** Bundled Roboto and Roboto Mono (`assets/fonts`, OFL), bundled so devices whose maker swaps the system font still show Roboto. The Material 3 type scale is used unchanged; emphasis is Roboto Medium (`AppTypeTokens.emphasis`). Technical values (URLs, versions, keys) are set in Roboto Mono.
- **App bars.** Every app bar is the Material 3 small app bar (Compose `AppBarTokens`, `AppBarSmallTokens`): `surface`, `surfaceContainer` once content scrolls under it (a `WidgetStateColor` on `scrolledUnder` in the app bar theme), the title in `titleLarge` (Material's default). The Overview's is a floating `SliverAppBar` (a Material 3 search app bar) that scrolls away behind a semi-transparent status bar scrim: a single full-width search bar (`OverviewSearch`) with no logo mark, whose trailing edge holds the user's profile picture as a 32dp circle (`UserAvatar`, inside an icon button), or else the initials of the display name (or username) — or a person icon when the key has no user — on `primaryContainer`; its bytes come through the Instance client, never as an image URL, and tapping it opens Settings.
- **Buttons.** The main action is filled, secondary actions tonal (`AppButton`, `AppBottomActions`), dismissive ones (Back, Cancel) text buttons. No outlined buttons. Every button is the Material 3 small button (`AppButtonTokens`, Compose `ButtonSmallTokens`): 40dp high (48dp touch target), fully round, 16dp before and after the content, a 20dp icon before the label in `labelLarge`; colours are Material's defaults. Buttons carry no error colour: a destructive action says so in its wording.
- **Icon buttons.** `AppIconButton` (standard, filled, tonal) keeps Material's 40dp icon button. `AppIconButton.compact` is the extra-small icon button (`AppIconButtonTokens`, Compose `IconButtonXSmallTokens`): a 32dp container, a 20dp icon in `onSurfaceVariant`, 6dp around it, its touch target still 48dp.
- **Dialogs.** `showAppConfirmDialog` is a Material 3 basic dialog (Compose `DialogTokens`): `surfaceContainerHigh`, 28dp corners (extraLarge), an optional icon in `secondary`, the headline in `headlineSmall`, and both actions (Cancel, the confirmation) as text buttons in `primary`. A destructive confirmation names the action ("Delete") and carries no error colour.
- **Navigation bar.** `AppNavigationBar` keeps Material's navigation bar: `surfaceContainer`, a pill indicator on `secondaryContainer` with the active icon in `onSecondaryContainer`, labels in `labelMedium`; the theme sets only the active label to `secondary` (Compose `NavigationBarTokens`; Flutter's default is `onSurface`), inactive ones stay `onSurfaceVariant`.
- **Text fields.** The input theme is the Material 3 outlined text field (no fill, 1dp `outline`, 2dp `primary` focused, 4dp corners); forms use `AppOutlinedTextField`, technical values with `monospace: true`.
- **Button groups.** A single choice among a few views of the same content (a filter sheet's categories, the Calendar's Upcoming/Past switch, the theme mode choice in Settings) is a Material 3 Expressive connected button group (`AppButtonGroup`); Flutter has none, so the wrapper builds it from filled buttons in the selected state. Values from Compose `ConnectedButtonGroupSmallTokens`, `ButtonSmallTokens`, `ButtonGroupDefaults` and `ToggleButtonDefaults` (`AppButtonGroupTokens`): 40dp buttons (48dp touch target) 2dp apart, the group's outer corners full, 8dp corners where buttons meet (4dp while pressed), the selected button fully round; unselected on `surfaceContainer` with `onSurfaceVariant` labels, selected on `primary` with `onPrimary`, labels `labelLarge` with 16dp on either side. The buttons share the width by the length of their labels. Screen readers hear each button as a checked or unchecked choice of a group.
- **Chips** keep the Material 3 defaults, and every chip does something when tapped. `AppInputChip` for an active filter, `AppActionChip` for an action such as a Source, `AppMenuChip` for a choice from a menu (a filter chip with a trailing dropdown arrow, selected while any option but the first, unfiltered one is chosen), `AppTagChip` for a tag (an assist chip, only on detail screens: a tap shows the Documents with that tag).
- **Wrappers.** Feature code uses the wrappers in `lib/core/widgets/` (`AppCard`, `AppListItem`, `AppSearchField`, `AppOutlinedTextField`, `AppTagChip`, `AppSheetLayout`, `AppButtonGroup`, `AppFilterSheet`, …), never the Material widget directly; extend the wrapper when a screen needs more.

## Patterns

### Lists

- Short lists are an `AppSegmentedList`: every row on its own `surfaceContainer` surface, 2dp apart, 16dp corners at the group's outer ends and 4dp between rows. Lazy, paged lists wrap each built row the same way with `appListSegment(index:, count:, child:)`; a short group inside a scrolling list or sheet uses `appListSegments(rows)`. Segments lie on whole physical pixels: each `AppListSegment` is laid out on whole pixels and moved onto the screen's pixel grid (`PixelSnapped`), and the 2dp gap is rounded to whole pixels; at a fractional pixel ratio (2.625) the 12dp gutter and 2dp gaps would otherwise put segment edges and row text between pixels, where they render soft.
- A long but fixed set of rows on a page (a form) is a `SingleChildScrollView` with a `Column`, not a `ListView`; the Upload screen is the exception: its rows (the sent files, the chosen files, the details) grow with the files, so it is a `ListView` with `listPagePadding`; in a sheet the rows go into `AppSheetLayout` as `appListSegments` groups.
- Pages with lists, the Overview and Settings included, have a 12dp side gutter (`listPagePadding`, `AppSpacingTokens.smd`); headers above a list (search bar, chips) keep 16dp.
- Rows are `AppListItem`s on the Material 3 row sizes:
  - **Two-line** (recent chats, past chats): `titleMaxLines: 1` and `subtitleMaxLines: 1`, title then kind and day, each ending in an ellipsis.
  - **Three-line** (every Document row: Documents, semantic results and the Overview's recent Documents, via `DocumentListRow`): correspondent as `overline`, one-line title, tag names or the search snippet as supporting text (two lines), date as `AppListTrailing.text` at the end of the first line so the lines below run to the edge.
  - **Calendar dates** (`CalendarEventItem`, Overview and Calendar): two-line, a `CalendarDayBadge` as leading image (56dp, 8dp corners; month and day on `surfaceContainerHighest`, today on `primaryContainer`) leading, how far away it is (and its time) as `AppListTrailing.text`, kind and Document below. The Calendar groups dates under `AppSectionHeading` month names.
- Leading Document thumbnails are Material 3 leading images (`AppListTokens`, Compose `ListTokens`): 56dp squares with 8dp corners (`ItemLeadingImageExpressiveShape`, `CornerSmall`), vertically centred (`DocumentThumbnail.listImage`).
- Segment surfaces are `surfaceContainer` on the `surface` page, 16dp outer corners (`ContainerShape`, `CornerLarge`), 4dp inner corners and 2dp apart (`SegmentedGap`). Compose's `ListTokens.ItemSegmentedContainerColor` names `surface`, which would vanish on a `surface` page; the app follows Compose's own `SegmentedListItems` sample, which sets `surfaceContainer`.
- A selected row (`AppListItem(selected:)`: the Document open beside the list, a Document picked in multi-select) is the Material 3 selected list item: `secondaryContainer` with 16dp corners (`ItemSelectedContainerShape`), title, overline, supporting and trailing text and icons in `onSecondaryContainer` (the list tile theme sets the colours, the wrapper the shape and its own label styles). In multi-select a picked row's thumbnail turns into a 40dp check avatar (`AppListTokens.leadingAvatar`) on `primary`.
- Rows for picking several options (`AppCheckListItem`) are one `CheckboxListTile` each: the checkbox leading, one tap target for the whole row, a count as trailing supporting text (`labelSmall`, `onSurfaceVariant`).
- Leading icons in settings-like lists sit in a tonal circle (`AppListLeading.tonalIcon`, `AppTonalIcon`), like Android's Settings app. One tone per group; `error` for destructive rows.
- Lists carry no pills or chips inside rows; details such as tag colours belong on the detail screen.
- Actions that add to a list (choose files, scan) are rows at the end of that list's group.
- A row that reports a failed outcome takes the `error` tone; actions that recover from it (Try again, change the URL) follow as rows.
- Where a group of rows needs a title (filter sheets, forms), it is an `AppSectionHeading`: the Material 3 list subheader, `titleSmall` in `primary`, inset 16dp. Settings-like screens use none.

### Cards and grids

- Cards are Material 3 filled cards (`AppCard`, `AppCardTokens`, Compose `FilledCardTokens`): flat (elevation 0), 12dp corners (`CornerMedium`), `surfaceContainerHighest`, or, when selected (the open Document beside the list, a Document picked in multi-select), `secondaryContainer` with `onSecondaryContainer` text, as a selected list item. In multi-select a card shows a round 24dp selection mark at its top end: `primary` with a check when picked, else `surface` with a 2dp `outline` (`AppSizeTokens.selectionOutline`).
- The Documents tab can switch between list and grid via an icon toggle in its app bar beside the sort menu (persisted locally; hidden in semantic search, whose snippet results stay a list). The grid adapts its column count to the available width (`AppCardTokens.gridMaxCrossAxisExtent`: 2 columns on phones and in the 360dp split pane, 3–4 on wider single-pane screens) with an 8dp gap (`AppCardTokens.gridSpacing`) and `listPagePadding` on the sides.
- Each `DocumentCard` puts a full-bleed 4:3 thumbnail (`DocumentThumbnail.cardMedia`, `BoxFit.cover` aligned to the top so the letterhead stays visible) over a 12dp-padded text area: up to two lines of title (`titleSmall`) and one metadata line (`correspondent · short date`, `bodySmall` in `onSurfaceVariant`), with no tags, snippets or extra card actions.

### Settings-like screens

Groups of rows, no section headings, one `AppSegmentedList` per group with vertical space between groups. Every action is a row in its group: no free-standing buttons or cards. Detail that only some users need moves to a sub-page reached by one row (for example the Instance page).

### Search

`AppSearchField` is Material's `SearchBar` (Compose `SearchBarTokens`): a 56dp pill on `surfaceContainerHigh` with the leading search icon, flat (no shadow; the token's level 3 elevation is tonal and already in the container colour). On the Overview it is the search field of a search app bar, full width with the user avatar in its trailing edge, on `surfaceContainer` (`AppBarTokens.SearchContainerColor`).

### Menus

Every menu is a Material 3 (Expressive) menu built on `MenuAnchor` and `MenuItemButton`, through the wrappers: `AppActionMenuButton` for actions (the Document detail's overflow), `AppMenuButton` for a choice behind an icon (sort order, and `AppChoiceListItem`'s rows), `AppMenuChip` for a choice shown as a chip (Library). The look is set once in the theme (`menuTheme`, `menuButtonTheme`) from `AppMenuTokens`, taken from Compose's `StandardMenuTokens` and `SegmentedMenuTokens` (24.1.2) and `MenuDefaults`: a 16dp container on `surfaceContainerLow` at elevation 3dp, no outline, 2dp above and below the items; items 44dp high (in a 48dp touch target), inset 4dp, 12dp padding, 4dp corners, 112–280dp wide with long labels ending in an ellipsis; labels in `labelLarge` `onSurface`, leading icons 20dp in `onSurfaceVariant`, 8dp before the label; disabled at 38%.

- Action items each lead with an icon. Material 3 menus have no error colour: a destructive item (Delete) looks like the others and asks for confirmation in a dialog.
- In a choice menu the chosen option is the selected item: a check in place of the icon, on `tertiaryContainer` with `onTertiaryContainer` content and 12dp corners; screen readers hear the options as checked or not. Other options carry no icon.

### Forms

Text fields first, then the choices as rows in an `AppSegmentedList` under an `AppSectionHeading`. A single choice is an `AppChoiceListItem` showing the current value as supporting text; a choice of several is a row that opens a check-list sheet and names the chosen ones. The main action is filled, at the bottom (`AppBottomActions`).

### Multi-step flows

As in Connect: the step label in `labelLarge` `primary`, a step indicator on colour roles without a frame, the step title in `headlineSmall`, the main action filled and Back a text button.

### Sheets

`AppSheetLayout` under the drag handle: the title in `headlineSmall` (a heading for screen readers), groups as `AppSectionHeading` plus `appListSegments`, `AppCheckListItem` for picking several, actions full width at the bottom (`AppBottomActions`). Filter sheets apply each change at once and close with Done.

### Filter sheets

Every filter sheet (Documents, Archive Chat) is an `AppFilterSheet`, so they are built the same way, top to bottom: the title Filters; a connected button group choosing the category (Tags | Correspondent | Document type | Date, the first selected when the sheet opens); for option categories, an `AppSearchField` ("Search tags", …) that narrows the listed options by name as the user types (case-insensitive, over the loaded options; clearing lists all again, no match shows a "No matching entries." row; switching category clears it) above one `appListSegments` group of `AppCheckListItem`s (tags pick several, an Archive Chat correspondent or document type one); for Date, the date rows (Created, and Added for Documents) directly as one `appListSegments` group without a search field; Done full width at the bottom. While options load or fail to, a state view stands in for the option rows (Date remains usable). The Archive Chat sheet has no Tags button: the Instance cannot narrow a question by tags (`POST /api/rag/chat` takes only dates, correspondent and document type). Tags match any of the picked ones; the sheet offers no any/all/none choice.

### Detail screens

Grouped `AppSegmentedList`s of `AppListItem`s with tonal icons: the field name as title, the value as subtitle, "–" when empty, technical values as a Roboto Mono subtitle. A status row (Processing Status) sits in its own group, `error`-toned when failed. Tags are `AppTagChip`s (assist chips) with a dot in the tag's colour in the Tags row, the only place tag colours appear. Tapping one closes the sheet and shows the Documents list filtered to that tag (in the Document's Library; search and other filters cleared, sort kept, a semantic search switched back to keywords: `showDocumentsWithTag`).

The Document detail always shows the file: no File/Details switch. The file fills the body below the app bar edge to edge (inside the safe area, without a frame or rounded surface); the PDF pages lie on `surfaceContainer`, images are fitted whole (contain). Floating controls over it (the PDF page bar) are flat pills on `surfaceContainerHigh`. The metadata opens from a Details icon (`info_outline`) in the app bar as a sheet (`showAppBottomSheet` at 0.6, draggable to full height, `AppSheetLayout` titled Details) holding the field groups plus the extracted Document text (collapsed preview with Show more/less and Copy, or "–" when empty). Document actions live in the app bar only: Ask as an icon, then Details, and Download, Share, Open in another app and (when Capabilities allow) destructive Delete in the overflow menu (`AppActionMenuButton`). Beside the list on a wide screen the detail behaves the same. Thumbnails (`AppThumbnail`) have rounded corners and no frame, a document icon in `onSurfaceVariant` on `surfaceContainerHigh` while there is no image.

### Primary create action

Adding Documents is a Material 3 FAB menu (`AddDocumentFab`, "Scan document" and "Upload file"), the same on the Overview and the Documents tab, hidden when the Capabilities exclude uploading: the 56dp FAB (`primaryContainer`, 16dp corners, `CornerLarge`) morphs into a round `primary` close button, items are flat `primaryContainer` pills (icon and label in one container) above it. No scrim; a tap outside closes it. On Documents it belongs to the list pane, so beside an opened Document on a wide screen it sits at the end of the list, not over the Document. Lists under it keep `AppSizeTokens.fabClearance` (88dp) free at their end. The open menu is laid out on whole physical pixels (`PixelSnapped`) and drawn without its entrance fade and clip once open: text in an opacity layer or between pixels renders soft.

### Snackbars

Short messages (a failed refresh, "Chat deleted" with Undo) are plain `SnackBar(content:, action:)`s; their look comes only from the snack bar theme (`AppSnackBarTokens`, after Compose `SnackbarTokens`, `Snackbar.kt` and `SnackbarHost.kt`): floating, 12dp from the screen edges, an `inverseSurface` container with 4dp corners at elevation level 3 (6dp), the message in `bodyMedium` `onInverseSurface`, the action in `labelLarge` `inversePrimary`. One line is 48dp high, two lines 68dp (16dp start padding, 14dp above and below the text). No colours, shapes or margins on a single snackbar.

### Chat

Questions are `primaryContainer` bubbles; answers are plain full-width text under a small AI mark, with no frame. Sources are `AppActionChip`s that open the source preview, in one line under the answer that swipes sideways across the whole width, starting in line with the answer text (the conversation's side gutter as its padding). "New chat" (Archive Chat) shows only once the conversation has a message; Document Chat has no such action. A failure is an inline row with "Try again". The message field (`AppMessageField`) is the same flat pill as the search bar. An empty chat shows a greeting-style header and its starter prompts as a segmented list.

### Whole-area states

Empty, not available, failed and first-load states that fill a screen or pane are an `AppStateView`: a plain 48dp icon (`AppSizeTokens.stateIcon`) in `onSurfaceVariant` (`error` for `AppStateView.error`), the title in `headlineSmall`, an optional short label such as "Not available" in `labelLarge`, the message in `bodyMedium` `onSurfaceVariant`, and the action as a tonal button. No frame, no pill. `AppStateView.loading` is a centred progress indicator.

States inside a page of other content are rows instead, as on the Instance page: `CapabilitiesStateView` shows a "checking" row, or the failure as an `error`-toned row followed by a "Check again" row, in an `AppSegmentedList`.

### Deleting from a list

Swipe the row away, then offer Undo in a SnackBar. Add a screen-reader action too, since swiping is not accessible.

The exception is a delete the Instance cannot take back, such as a Document: swiping it (or its screen-reader action) first asks in a confirmation dialog (confirmDocumentDelete), the row only goes once the user confirms and the Instance has deleted it, and the outcome is a plain SnackBar without Undo.
