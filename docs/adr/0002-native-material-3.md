# The UI follows native Material 3, not a custom design language

The first redesign gave the app its own "Ink" look on top of Material: hairline-framed cards, accent-filled bubbles, a custom FAB with labelled chips over a scrim, Geist type with tightened tracking. In use it read as unfamiliar next to the Android apps around it, and every screen needed its own decisions. We now start from the Material 3 component and its defaults and keep only brand, accent and copy as our own (rules in `docs/design.md`).

## Consequences

- **Roboto is bundled** rather than taken from the system, because some device makers replace the system font; this costs about 1.4 MB of assets.
- **Spec values come from the Jetpack Compose Material 3 token sources**, because m3.material.io cannot be read without a browser. When the two disagree, the published spec wins.
- **Some earlier product choices were reversed with it:** the Overview's dimmed backdrop behind the Speed-Dial (spec #49) and correspondent/tag pills in Document rows. Material 3 has no scrim behind a FAB menu and no chips inside list items.
