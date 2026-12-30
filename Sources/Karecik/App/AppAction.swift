import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Everything Karecik can do from outside its windows. Menu bar, global hotkeys, the
/// karecik:// URL scheme, and Settings all read this one list.
enum AppAction: String, CaseIterable, Identifiable {
    case captureArea = "capture/area"
    case captureScreen = "capture/screen"
    case captureWindow = "capture/window"
    case captureActiveWindow = "capture/active-window"
    case captureScrolling = "capture/scrolling"
    case captureRepeat = "capture/repeat"
    case captureDelayed = "capture/delayed"
    case recordScreen = "record"
    case recognizeText = "text"
    case pickColor = "color"
    case openClipboard = "open/clipboard"
    case openFile = "open/file"
    case pinClipboard = "pin/clipboard"
    case restoreLast = "restore"
    case showLibrary = "library"
    case showSettings = "settings"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .captureArea: String(localized: "Capture Area")
        case .captureScreen: String(localized: "Capture Screen")
        case .captureWindow: String(localized: "Capture Window")
        case .captureActiveWindow: String(localized: "Capture Active Window")
        case .captureScrolling: String(localized: "Scrolling Capture")
        case .captureRepeat: String(localized: "Repeat Last Area")
        case .captureDelayed: String(localized: "Delayed Capture")
        case .recordScreen: String(localized: "Record Screen")
        case .recognizeText: String(localized: "Copy Text or QR Code")
        case .pickColor: String(localized: "Pick Color")
        case .openClipboard: String(localized: "Open Clipboard Image")
        case .openFile: String(localized: "Open Image…")
        case .pinClipboard: String(localized: "Pin Clipboard Image")
        case .restoreLast: String(localized: "Reopen Last Screenshot")
        case .showLibrary: String(localized: "Library")
        case .showSettings: String(localized: "Settings…")
        }
    }

    var symbol: String {
        switch self {
        case .captureArea: "rectangle.dashed"
        case .captureScreen: "display"
        case .captureWindow: "macwindow"
        case .captureActiveWindow: "macwindow.on.rectangle"
        case .captureScrolling: "arrow.up.and.down.text.horizontal"
        case .captureRepeat: "arrow.counterclockwise"
        case .captureDelayed: "timer"
        case .recordScreen: "record.circle"
        case .recognizeText: "text.viewfinder"
        case .pickColor: "eyedropper"
        case .openClipboard: "doc.on.clipboard"
        case .openFile: "folder"
        case .pinClipboard: "pin"
        case .restoreLast: "clock.arrow.circlepath"
        case .showLibrary: "photo.on.rectangle"
        case .showSettings: "gearshape"
        }
    }

    /// Mirrors the system's Command-Shift-3/4/5 with Option-Shift, so nothing has to be
    /// turned off in System Settings first.
    var defaultHotkey: KeyCombo? {
        let mods: NSEvent.ModifierFlags = [.option, .shift]
        switch self {
        case .captureScreen: return KeyCombo(keyCode: kVK_ANSI_3, modifiers: mods)
        case .captureArea: return KeyCombo(keyCode: kVK_ANSI_4, modifiers: mods)
        case .captureWindow: return KeyCombo(keyCode: kVK_ANSI_5, modifiers: mods)
        case .captureScrolling: return KeyCombo(keyCode: kVK_ANSI_6, modifiers: mods)
        case .recordScreen: return KeyCombo(keyCode: kVK_ANSI_7, modifiers: mods)
        case .recognizeText: return KeyCombo(keyCode: kVK_ANSI_2, modifiers: mods)
        case .captureRepeat: return KeyCombo(keyCode: kVK_ANSI_1, modifiers: mods)
        default: return nil
        }
    }
}

/// A keyboard shortcut by physical key.
struct KeyCombo: Codable, Equatable, Hashable {
    var keyCode: Int
    var modifierBits: UInt
    init(keyCode: Int, modifiers: NSEvent.ModifierFlags) {
        self.keyCode = keyCode
        modifierBits = modifiers.intersection([.command, .option, .control, .shift]).rawValue
    }
    var modifiers: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: modifierBits) }
}
