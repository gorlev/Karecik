# Development

## Layout

- `Sources/KarecikKit`: pure logic. Model, rendering, stitching, measuring, formats. No windows, no permissions, fully unit tested.
- `Sources/Karecik`: the app. AppKit windows with SwiftUI content, main-actor by default.
- `Tests/KarecikKitTests`: Swift Testing.

## Build, test, look

```bash
swift build
swift test
./build.sh --open                              # app bundle, installed to ~/Applications
.build/debug/Karecik --snapshot build/shots    # every screen as PNG, light and dark, no permissions needed
ONLY=editor .build/debug/Karecik --snapshot build/shots
```

## Rules

- macOS 14 is the minimum. Newer APIs go behind `if #available`.
- No third-party dependencies and no private APIs.
- No network code outside `UploadConnection.swift`. No analytics, no update pings.
- Annotation coordinates are base-image pixels, origin top left. Convert to points only for display.
- The canvas and every export draw through `ShotRenderer`.
- User-facing strings are literals in `Text("…")` or `String(localized: "…")`. English is the source, `Resources/<language>.lproj` holds the others (color names in `Colors.strings`). `tools/check-strings.sh` finds missing and unused entries. A new language also goes into `CFBundleLocalizations` in `Info.plist.in`.
- The website speaks the same languages: `site/lang/<language>.js`, the list in `site/boot.js`, the menu in `site/index.html`, and `site/img/editor-<language>-*.webp`. `tools/check-site.mjs` finds missing lines. `tools/build-site.mjs` makes what gets published in `dist/site`: one address per language and the sitemap. When features change, update `site/llms.txt` too.
- Colors, spacing, and motion come from `Theme`. One accent. Respect Reduce Motion. Every icon button has `.help` and an accessibility label.
- Comments say why, not what. No dead code.

## Versions and releases

`VERSION` holds the version. Fixes raise the last number (1.0.1), new features the middle one (1.1.0).

1. With every change a user would notice, add a line under *Unreleased* in `CHANGELOG.md`, in *Added*, *Changed*, or *Fixed*.
2. To release, rename *Unreleased* to the new version with its date, start an empty *Unreleased*, update the links at the bottom, and update `VERSION`.
3. Push `main` and run `tools/release.sh`. It tests, builds `Karecik-AppleSilicon.dmg` and `Karecik-Intel.dmg`, and drafts a release with the notes from the changelog.
4. Try the disk images from the draft, then publish it. That creates the tag.

`tools/make_dmg.sh` builds only the disk images. Releases are signed with one self-signed certificate, made once by `tools/make_certificate.sh` and kept outside the repository, so macOS keeps the Screen Recording permission across updates.
