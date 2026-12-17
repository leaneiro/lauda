# Lauda

A native macOS Markdown editor with a dual-pane layout: you write on the left
and see the rendered Markdown on the right, updated as you type.

## Features

- **Dual pane**: editor on the left, formatted preview on the right, with
  two-way scroll sync and an adjustable divider whose position is remembered.
  Scrolling is aligned by block (heading, paragraph, image, table), so large
  images and tables don't throw the two sides out of step. A chain on the
  divider lets the panes scroll apart, to read one place while writing in
  another, and brings the editor back to the preview when they rejoin.
- **Instant preview**: renders on every keystroke, with no debounce. A
  block-level DOM diff repaints only what changed.
- **View modes**: editor only (⌘1), split (⌘2) or preview only (⌘3), also
  available from the toolbar. Preview-only mode offers three text widths.
- **Polished preview**: headings, lists, task lists (`- [ ]`), GFM tables,
  code with syntax highlighting for 17 languages, quotes, images and links
  (which open in the browser).
- **Editor highlighting**: light Markdown syntax highlighting while you edit.
- **Export**: standalone HTML with the preview's look (⌥⇧⌘E) and paginated
  PDF (⇧⌘E), from the File menu.
- **Outline**: a toolbar button lists the headings (H1 to H6) and takes both
  panes, and the caret, to the one you pick.
- **Find**: ⌘F works in every view mode, with a match counter.
- **Images**: drag an image into the editor or paste a screenshot. It's
  copied next to the document and the Markdown link is written for you.
- **Welcome guide**: opens on first launch, in the system language, as an
  untitled document to experiment with. Reopen it from Help → Welcome Guide.
- **Languages**: follows the system language. English (the base language) and
  Brazilian Portuguese are reviewed; German, Simplified Chinese, French,
  Japanese and Spanish are drafts awaiting review by native speakers (see
  [CONTRIBUTING.md](CONTRIBUTING.md)).
- **Writing shortcuts**: ⌘B, ⌘I, ⌘U, ⇧⌘X and ⌘K in the Format menu; Return continues
  lists (including task and numbered lists); Tab and Shift-Tab indent items.
  Brackets, quotes and the `*`, `_` and `` ` `` markers close themselves, and
  typed over a selection they wrap it.
- **Small comforts**: pasting a URL over a selection creates `[text](url)`;
  `->` and `<-` become → and ← outside code; the status bar shows the word
  count, reading time and save state.
- **Settings** (⌘,): appearance (automatic, light or dark; automatic by default),
  editor font and size, preview font, size and line height, and strict line
  breaks. By default each Return breaks the line in the preview; in strict
  mode, standard Markdown rules apply.
- **Tabs**: every document opens as a tab of one window, and the files you
  leave open come back when you open Lauda again. ⇧⌘] and ⇧⌘[ switch tabs;
  ⌘W or a middle click closes one.
- **Native documents**: open and save `.md` files, autosave, undo, rename
  from the window title, and recent files.

## Requirements

macOS 14 Sonoma or later. Lauda keeps its documents with AppKit and draws
its window with SwiftUI, on APIs that arrived between macOS 11 and 14:
SwiftUI's toolbar and title in an AppKit window, Observation, menus and
settings, `String(localized:)` for the translations, and the isolated
script world that keeps the preview safe.
Supporting older versions would mean rewriting those parts, and macOS 14
already covers every version that still receives security updates.

The app is universal: it runs natively on Apple silicon and on Intel Macs.

Building needs Xcode 26 or later, or the matching Command Line Tools: the
toolbar's Liquid Glass comes from the macOS 26 SDK. The app itself still
runs on macOS 14.
Xcode's `xcstringstool` compiles the translations; without it the app
still builds, in English only. `make core-ios` builds the text core for
iOS and needs Xcode itself, for its iOS SDK.

The iPhone and iPad app runs on iOS 26 or later. Its Xcode project is
written from `iOS/project.yml` by [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`).

## Building

```bash
make app       # builds build/Lauda.app (universal)
make run       # builds and opens the app
make dev       # debug build (swift build)
make core-ios  # the text core (LaudaCore) built for iOS
make ios       # the iPhone and iPad app, built for the simulator
make dmg       # disk image for distribution
make icon      # rebuilds the app icon from Resources/Icons
make clean
```

Run the tests with `swift test`. While iterating, `ARCHS=arm64 make run`
(or `x86_64` on an Intel Mac) builds for your Mac only, which is quicker.

The project is a plain SwiftPM package. `Scripts/build-app.sh` assembles the
`.app` bundle from the executable and `Support/Info.plist` and signs it ad
hoc. You can also open the folder in Xcode and run the `Lauda` target.

To run the iPhone app on a phone, run `make ios-project`, open
`iOS/LaudaPhone.xcodeproj` in Xcode, pick your team under Signing &
Capabilities and run the `LaudaPhone` scheme.

## Project layout

```
Sources/Lauda/               # the Mac app
  App/                       # app entry, menus, menu-to-window bridges
  Workspace/                 # the one window: its tabs and each document's panes
  Window/                    # document view: split view, toolbar, outline, find bar
  Document/                  # Markdown document, recent files, welcome guide
  Editor/                    # NSTextView editor: find, images
  Preview/                   # WKWebView and the document's images
  Export/                    # HTML and PDF export
  Settings/                  # settings model and Settings window
Sources/LaudaCore/           # the text core, shared by the Mac and the iPhone apps
  Editor/                    # typing rules (lists, pairs, formatting), highlighting
  Preview/                   # HTML renderer, preview.css and preview.js
  Sync/                      # scroll position shared by the two panes
  Outline.swift              # document outline
  TextEncoding.swift         # a file's bytes to text and back
Resources/                   # string catalogs, welcome guides, icons
Support/Info.plist           # document types and bundle metadata
iOS/                         # the iPhone and iPad app (SwiftUI, XcodeGen project)
Scripts/                     # .app, DMG and icon builds
Tests/LaudaTests/       # unit tests
```

## Contributing

Translations are the easiest way to help. See [CONTRIBUTING.md](CONTRIBUTING.md)
for how to review a language, add a new one and test it.

## License

Lauda is released under the MIT License. See [LICENSE](LICENSE).

The preview embeds a small subset of [Newsreader](https://github.com/productiontype/Newsreader),
used for the app's name, under the SIL Open Font License 1.1
(`Sources/LaudaCore/Preview/Newsreader-OFL.txt`).
