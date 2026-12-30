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
- Colors, spacing, and motion come from `Theme`. One accent. Respect Reduce Motion. Every icon button has `.help` and an accessibility label.
- Comments say why, not what. No dead code.
