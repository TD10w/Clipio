# Clipio

A fork of [Maccy](https://github.com/p0deje/Maccy) — a lightweight macOS clipboard manager.
Licensed under MIT. This fork is a personal customization project.

## Project Goal

Rebuild the UI/UX while keeping Maccy's lightweight, fast core. Inspired by Supaste's card-based design.

## Development Workflow (always follow)

The owner has no coding background. Their job is product judgment ("does this look/feel right");
the assistant's job is everything technical. Optimize for **fewest manual build-and-look cycles**.

1. **Compile-check before every handoff.** After editing, run:
   `xcodebuild -project "Clipio.xcodeproj" -scheme "Clipio" -configuration Debug build CODE_SIGNING_ALLOWED=NO`
   Only hand off to the owner once it reports `BUILD SUCCEEDED`. Never make them discover a
   syntax/type error with their own `Cmd+R`.
2. **Decide before building.** For anything non-trivial, agree on what we're building (sketch/mockup
   or a short spec) before writing code. Avoid changing direction mid-implementation.
3. **Batch related changes.** Group several related edits into one build, instead of one-change-one-build.
4. **Commit working checkpoints.** After each stable, verified state, `git commit` so experiments can
   be reverted with one command. Tell the owner the short hash.
5. **Ask for specific feedback.** Encourage "the image is too small" / "it didn't switch" over "it's wrong."
6. **Verify user-facing claims against the built app, not the source tree.** Whether a
   file exists in the repo says nothing about whether it ships. Before claiming that
   users see (or don't see) something, check the product:
   `ls "$(ls -d ~/Library/Developer/Xcode/DerivedData/Clipio-*/Build/Products/Debug/Clipio.app)/Contents/Resources"`.
   This rule exists because two confident claims about localization were both wrong —
   the folders in question had never been compiled.
7. **Never discard path context in a scan whose conclusion depends on location.**
   Piping `find` through a `sed` that strips directory prefixes produced a tidy list
   that hid the fact that `.lproj` folders live in three different directories, and a
   wrong conclusion followed directly from the missing prefix. Aggregate on full paths,
   and state the scope inside the claim ("in `Clipio/*.lproj/Localizable.strings`, …")
   so a narrow measurement cannot masquerade as a broad one.
8. Everything is named **Clipio** — scheme, targets, source folders, and display name.
   New `.swift` files must be registered in `Clipio.xcodeproj/project.pbxproj` (manual groups,
   not auto-synced) — the assistant can edit the pbxproj directly instead of asking the owner to add files.

## App Identity

- **Name**: Clipio
- **Based on**: Maccy (fork of `p0deje/Maccy`, forked at `TD10w/Maccy`)
- **Bundle ID**: `com.clipio.app`

## UI Vision

Replace Maccy's vertical list with a **horizontal card shelf** that drops down from the menu bar:
- Wide, short window (shelf shape, ~120px tall)
- Cards scroll horizontally
- Each card shows: image thumbnail / text preview / color swatch depending on content type
- Card footer: source app icon + time ago
- Search bar stays at top

## What Already Works in Maccy (don't re-implement)

- Image preview on hover (slideout panel, right side)
- Source app icon display (settings toggle, already exists)
- Clipboard polling every 500ms (lightweight, near-zero CPU)
- SwiftData storage (~30-60 MB RAM normal usage)
- Fuzzy/regex/exact search

## What We're Adding

| Feature | Status |
|---|---|
| Horizontal card layout (`CardItemView`, `HistoryListView`) | ✅ Done |
| Wide+short shelf, drops from top-center of screen | ✅ Done |
| Per-card shortcut number badge + pin indicator | ✅ Done |
| Color value → color swatch card | ✅ Done |
| Settings + quit icons in header | ✅ Done |
| Drag card out to paste (text + image as PNG) | ✅ Done (image drag occasionally flaky) |
| Hover preview popup (`PreviewPopupPanel`, below shelf) | ✅ Done; tuning size/layout |
| Rename to Clipio + new app icon | ✅ Done |
| Star types: stars live behind ⭐ (everyday shelf shows only recent copies). Resting on ⭐ floats a row (All / media / links / text / colors / files, auto-classified) for one-click access; in the ⭐ view the row stays inline to switch types; ⭐ again or Esc returns to recent copies; everyday search shows stars flat | ✅ Done (`StarGroup`, `StarGroupTabsView`) |
| Drag to reorder | ❌ Dropped (kept lightweight) |
| Integrated slideout preview (original Maccy) | ❌ Removed; replaced by popup |

## Key Files (the live card-shelf tree)

The panel content is `ContentView → HeaderView → HistoryListView → CardItemView`,
plus a separate hover preview window. The old Maccy vertical-list views have been
deleted (commit removing the dead UI island), so don't go looking for `ListItemView`,
`HistoryItemView`, `SlideoutView`, etc. — they're gone.

- `Clipio/Views/CardItemView.swift` — the individual clipboard card (image / text / color)
- `Clipio/Views/HistoryListView.swift` — the horizontal card shelf (LazyHStack in a ScrollView)
- `Clipio/Views/HeaderView.swift` — search field + clear/settings/quit controls
- `Clipio/Views/FloatingGlassStyle.swift` — shared sizes, radii, tints for the shelf/cards
- `Clipio/PreviewPopupPanel.swift` / `Clipio/Views/PreviewItemView.swift` — hover preview below the shelf
- `Clipio/FloatingPanel.swift` — the shelf window (size/position; drops from top-center)
- `Clipio.xcodeproj` — app target, bundle ID, and icon configuration
- New `.swift` files must be registered manually in `Clipio.xcodeproj/project.pbxproj`

The old slideout-preview controller (`SlideoutController`) and the window-resize
machinery it drove have been removed; the shelf is fixed-size (no `.resizable`),
and the only preview is the hover popup (`PreviewPopupPanel`). The dormant
multi-select infra in `NavigationManager` (the `extend*` selection methods) is the
last known leftover, kept for a future pass.

## Repository Layout & Naming

Everything on disk is named **Clipio** — source folders (`Clipio/`, `ClipioTests/`,
`ClipioUITests/`), the scheme, the targets, and `Clipio.xctestplan`. If you find a
`Maccy` path reference anywhere, it is a leftover and should be fixed.

Three deliberate exceptions that must **not** be renamed:

- `Clipio/Storage.swift` writes to `~/Library/Application Support/Maccy/Storage.sqlite`.
  Changing this path orphans existing users' clipboard history; it needs a migration first.
- `fromMaccy` (pasteboard marker) — the symbol name is cosmetic, but its rawValue is
  already `com.clipio.app`, which is what actually matters.
- Upstream issue links in code comments (`github.com/p0deje/Maccy/issues/...`).

Top-level directories: `Clipio*` (code), `docs/` (notes, plans, specs, screenshots),
`Designs/` (design assets, incl. `Designs/explorations/` — formerly `output/`),
`scripts/` + `tests/` (zsh release/verification scripts — run them with `zsh`, not `bash`;
they use zsh-only `${0:A:h:h}`).

## Localization

Localized strings live in **three** places, not one:

- `Clipio/*.lproj/` — `Localizable.strings` (main shelf UI)
- `Clipio/Settings/*.lproj/` — the six settings-pane tables
- `Clipio/Views/*.lproj/` — `PreviewItemView.strings`

**Invariant:** the languages on disk must match `knownRegions` in the pbxproj — 31,
identical in all three directories. A `.lproj` that is not in `knownRegions` is never
built into the app, so it is dead weight, not a shipping language. Ten such orphan
folders were removed. Adding a language means editing `knownRegions` *and* adding the
files to the matching PBXVariantGroups; adding a key means adding it to all 31 files.

Dead upstream keys were removed from `Localizable.strings` (15 of 30). Keep it that way.

Note: the accessibility-permission alert in `Clipio/Accessibility.swift` is currently
hardcoded English and does **not** go through Localizable.strings. That is a known gap,
not an oversight to "fix" silently.

## Working-Tree Hygiene

97 Finder-style duplicate files (`Search 2.swift`, `Views 3/`) had accumulated in the
working tree and were removed. The cause was never identified — `~/Documents` is a
plain folder, not iCloud-synced, so the obvious explanation was ruled out. None have
reappeared since.

Do **not** add a `.gitignore` pattern for them. `* [0-9].*` looks right but silently
matches real assets: `Clipio/Assets.xcassets/paperclip.imageset/clip.fill.dark_32 1.png`
is a genuine dark-appearance icon referenced by `Contents.json`. A rule like that would
make a missing icon fail silently. Untracked junk shows up in `git status` anyway.

To check for real duplicates, compare against the original before deleting anything:

    find . -name '* 2.*' -not -path './.git/*' -not -path './build/*'

## What We Decided NOT to Do

- Website screenshot preview (requires network fetch per URL, kills lightweight feel)
- User-defined category/tag system (needs database schema changes, too complex).
  Star types are the deliberate lightweight alternative: grouping is derived from
  content type at runtime (`StarGroup.classify`), nothing is stored, no migration.
- Cloud sync (defeats the privacy-first design)
