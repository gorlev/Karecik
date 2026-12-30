<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/logo-dark.svg">
    <img src="docs/images/logo-light.svg" width="112" alt="Karecik logo: four viewfinder corners around a small square">
  </picture>
</p>

<h1 align="center">Karecik</h1>

<p align="center">
  A small, fast screenshot app for macOS that keeps your screen to itself.<br>
  <sub><i>karecik</i> (kah-reh-jeek), Turkish: little frame</sub>
</p>

<p align="center">
  <a href="https://github.com/gorlev/Karecik/actions/workflows/ci.yml"><img src="https://github.com/gorlev/Karecik/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-16181D" alt="macOS 14 or later">
  <img src="https://img.shields.io/badge/dependencies-none-16181D" alt="No dependencies">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPLv3-FF4F1F" alt="GNU GPL v3"></a>
</p>

<p align="center"><img src="docs/images/demo.svg" width="860" alt="Karecik selects a window, marks it up, hides private details, and puts a backdrop behind it"></p>

<p align="center">
  <a href="https://github.com/gorlev/Karecik/releases/latest/download/Karecik-AppleSilicon.dmg"><b>Download for Apple silicon</b></a> &nbsp;·&nbsp;
  <a href="https://github.com/gorlev/Karecik/releases/latest/download/Karecik-Intel.dmg"><b>Download for Intel</b></a> &nbsp;·&nbsp;
  <a href="https://gorlev.github.io/Karecik/">Website</a> &nbsp;·&nbsp;
  <a href="#build-it-yourself">Build it yourself</a>
</p>

A screenshot app can see everything you do. Karecik is open source, uses only Apple frameworks, and makes no network connections unless you set up upload to your own storage. [How that is enforced](SECURITY.md).

## What it does

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/editor-dark.png">
    <img src="docs/images/editor-light.png" width="860" alt="The Karecik editor with an annotated screenshot">
  </picture>
</p>

| | |
| :-: | :-: |
| <img src="docs/images/capture.png" alt="Selecting an area with the loupe"> | <img src="docs/images/backdrop.png" alt="A backdrop behind a screenshot"> |
| Select to the pixel, with a loupe that reads colors | Put a backdrop behind it |
| <img src="docs/images/library.png" alt="The library"> | <img src="docs/images/welcome.png" alt="The welcome tour"> |
| Find old captures by the words inside them | Practice on a small harbor scene first |

**Capture.** Area, window, active window, whole screen, scrolling pages, a delay, or the last area again.

**Mark up.** Arrows, lines, shapes, pen, highlighter, text, numbered steps, magnifier, spotlight, ruler, and crop. Cut a strip out of the middle and the rest closes up. Edits stay editable.

**Hide.** Pixelate, blur, erase, or cover. *Hide Sensitive Info* finds emails, phone and card numbers, IBANs, IP addresses, and keys for you. Check the result before you share it.

**Read.** Copy text or a QR code straight from the screen. Pick a color and see its contrast.

**Record.** MP4 or GIF, with click rings, microphone, and system sound. MP4 only for sound.

**Keep.** Pin a capture above other windows, drag it into any app, or find it later in the library.

**Share.** Upload to your own S3-compatible bucket or server. Off until you set it up.

## Shortcuts

Hold <kbd>⌥</kbd> <kbd>⇧</kbd> and press a number. You can change them in Settings.

| Key | Action | Key | Action |
| :-: | --- | :-: | --- |
| <kbd>1</kbd> | Repeat last area | <kbd>5</kbd> | Window |
| <kbd>2</kbd> | Copy text or QR code | <kbd>6</kbd> | Scrolling capture |
| <kbd>3</kbd> | Screen | <kbd>7</kbd> | Record |
| <kbd>4</kbd> | Area | | |

In the editor every tool has a letter: <kbd>A</kbd> arrow, <kbd>T</kbd> text, <kbd>B</kbd> hide, <kbd>K</kbd> backdrop. Hover a tool to see its letter.

## Install

1. Download Karecik for [Apple silicon](https://github.com/gorlev/Karecik/releases/latest/download/Karecik-AppleSilicon.dmg) or [Intel](https://github.com/gorlev/Karecik/releases/latest/download/Karecik-Intel.dmg). You need macOS 14 or later. In the Apple menu, About This Mac shows a **Chip** on Apple silicon and a **Processor** on Intel.
2. Drag Karecik into Applications and open it.
3. macOS blocks the first launch, because the app is not notarized by Apple. Open System Settings > Privacy & Security, scroll down, and choose **Open Anyway**.

### Build it yourself

With Xcode 26 or later:

```bash
git clone https://github.com/gorlev/Karecik.git
cd Karecik
./build.sh --open
```

This installs Karecik to `~/Applications`.

### Permissions

macOS asks for these permissions when you first need them:

| Permission | Used for |
| --- | --- |
| Screen Recording | Every capture |
| Accessibility | Automatic scrolling only. You can scroll by hand without it. |
| Microphone | Recording your voice |

## Automate

Every action has a link, for scripts, launchers, and macro keys:

```bash
open "karecik://capture/area"
```

Others: `capture/screen`, `capture/window`, `capture/active-window`, `capture/scrolling`, `capture/repeat`, `capture/delayed`, `record`, `text`, `color`, `open/clipboard`, `open/file`, `pin/clipboard`, `restore`, `library`, `settings`.

## Contribute

See [CONTRIBUTING.md](CONTRIBUTING.md), [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md), and the [changelog](CHANGELOG.md). The app speaks English, Turkish, German, French, Spanish, Italian, Brazilian Portuguese, Japanese, Korean, and Simplified Chinese. Corrections from native speakers are welcome.

## License

[GNU GPL v3](LICENSE). You may use, change, and share the code. If you distribute it, modified or not, you must offer the source under the same license. The name and logo are not included: see [TRADEMARK.md](TRADEMARK.md).
