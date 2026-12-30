import AppKit
import Carbon.HIToolbox

extension KeyCombo {
    /// Symbols in the system's order, then the key: ["⌥", "⇧", "4"].
    var glyphs: [String] { modifierGlyphs + [keyLabel] }
    var label: String { glyphs.joined() }

    var modifierGlyphs: [String] { modifiers.glyphs }

    var keyLabel: String {
        if let name = Self.named[keyCode] { return name }
        return Self.character(for: keyCode)?.uppercased() ?? "?"
    }

    /// Without one of these a global shortcut would swallow normal typing.
    var isUsable: Bool { !modifiers.intersection([.command, .option, .control]).isEmpty || Self.fKeys.contains(keyCode) }

    var carbonModifiers: UInt32 {
        var bits = 0
        if modifiers.contains(.command) { bits |= cmdKey }
        if modifiers.contains(.option) { bits |= optionKey }
        if modifiers.contains(.control) { bits |= controlKey }
        if modifiers.contains(.shift) { bits |= shiftKey }
        return UInt32(bits)
    }

    /// For showing the shortcut in a menu.
    var menuKeyEquivalent: String {
        if let scalar = Self.menuScalars[keyCode].flatMap(UnicodeScalar.init) { return String(Character(scalar)) }
        return Self.character(for: keyCode)?.lowercased() ?? ""
    }

    /// The character on the key in the current keyboard layout.
    private static func character(for keyCode: Int) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        var dead: UInt32 = 0, length = 0
        var chars = [UniChar](repeating: 0, count: 4)
        let status = data.withUnsafeBytes { bytes in
            UCKeyTranslate(bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress!, UInt16(keyCode), UInt16(kUCKeyActionDisplay),
                           0, UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, 4, &length, &chars)
        }
        guard status == noErr, length > 0 else { return nil }
        let text = String(utf16CodeUnits: chars, count: length).trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
        return text.isEmpty ? nil : text
    }

    private static let fKeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
                                kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20]

    private static let named: [Int: String] = {
        var names = [
            kVK_Space: String(localized: "Space"), kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "⎋",
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
            kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟", kVK_ANSI_KeypadEnter: "⌤",
        ]
        for (i, key) in fKeys.enumerated() { names[key] = "F\(i + 1)" }
        return names
    }()

    private static let menuScalars: [Int: Int] = {
        var scalars = [
            kVK_Space: 0x20, kVK_Return: 0x0D, kVK_Tab: 0x09, kVK_Delete: 0x08, kVK_Escape: 0x1B,
            kVK_ForwardDelete: NSDeleteFunctionKey, kVK_LeftArrow: NSLeftArrowFunctionKey, kVK_RightArrow: NSRightArrowFunctionKey,
            kVK_UpArrow: NSUpArrowFunctionKey, kVK_DownArrow: NSDownArrowFunctionKey, kVK_Home: NSHomeFunctionKey,
            kVK_End: NSEndFunctionKey, kVK_PageUp: NSPageUpFunctionKey, kVK_PageDown: NSPageDownFunctionKey,
        ]
        for (i, key) in fKeys.enumerated() { scalars[key] = NSF1FunctionKey + i }
        return scalars
    }()
}

extension NSEvent.ModifierFlags {
    /// In the system's order: control, option, shift, command.
    var glyphs: [String] {
        [(NSEvent.ModifierFlags.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")].filter { contains($0.0) }.map(\.1)
    }
}
