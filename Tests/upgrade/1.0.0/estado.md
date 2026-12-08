# Lauda 1.0.0, as it was left

What a reader who used 1.0.0 finds on opening the newest version.
`UpgradeTests` checks each item below against `RichState`.

Recorded by `UpgradeFixtureScenario` on a macOS test VM (macOS 26.6.2,
Swift 6.4), from fake documents in `/tmp/lauda-upgrade-1.0.0`. The
bookmarks keep that path, the VM's volume (its UUID and its name,
"Macintosh HD"), each file's id there and a sandbox token only that VM
can use. No user name and no home folder. On another Mac they resolve by
the path, so the documents go back there before the test.

## In this folder

- `com.carneirolabs.lauda.plist`: the app's preferences domain.
- `documents/`: the files the tabs and Open Recent point at. `gone.md`
  is missing on purpose: it was deleted after the app stored it.

## Settings

- Appearance: Dark.
- Editor font: Menlo, 16 pt.
- Preview font: System (Serif), 18 pt, line height 1.8, strict line
  breaks on.

## Window

- Preview only, with the preview width at Wide.
- The divider at 0.62, when the panes are back side by side.
- The welcome guide does not open again.
- The window's size and place are not here: AppKit keeps them only in
  the real preferences, which tests never touch.

## Tabs

In this order, with `notes/draft.md` in front:

1. `ideas.md`
2. `notes/draft.md`
3. `Diário de bordo 🚢.md`

`gone.md` was the second tab and does not come back.

## Open Recent

Most recent first:

1. `…/notes/draft.md`
2. `…/archive/draft.md`
3. `Diário de bordo 🚢.md`
4. `ideas.md`

`gone.md` was stored between the last two and is not listed.
