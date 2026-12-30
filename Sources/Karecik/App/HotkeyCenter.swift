import AppKit
import Carbon.HIToolbox
import Observation

/// Global shortcuts through Carbon, which needs no permission.
@Observable
final class HotkeyCenter {
    static let shared = HotkeyCenter()

    enum Conflict: Equatable { case sameAs(AppAction), system, otherApp }

    /// Actions whose shortcut another app or the system already owns.
    var failed: Set<AppAction> { Set(conflicts.keys) }
    private(set) var conflicts: [AppAction: Conflict] = [:]

    @ObservationIgnored private var registered: [EventHotKeyRef] = []
    @ObservationIgnored private var handler: EventHandlerRef?
    @ObservationIgnored private var suspended = false
    private static let signature: OSType = 0x4B52_434B // "KRCK"
    private static let isSnapshotRun = CommandLine.arguments.contains("--snapshot")

    func reload() {
        guard !Self.isSnapshotRun else { return }
        registered.forEach { UnregisterEventHotKey($0) }
        registered = []
        guard !suspended else { return }
        installHandler()

        let system = Self.systemShortcuts()
        var found: [AppAction: Conflict] = [:]
        var owners: [KeyCombo: AppAction] = [:]
        for (index, action) in AppAction.allCases.enumerated() {
            guard let combo = AppSettings.shared.hotkey(for: action) else { continue }
            if let owner = owners[combo] { found[action] = .sameAs(owner); continue }
            owners[combo] = action
            // The system wins over apps without telling them: registering would succeed and never fire.
            if system.contains(combo) { found[action] = .system; continue }
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: Self.signature, id: UInt32(index))
            let status = RegisterEventHotKey(UInt32(combo.keyCode), combo.carbonModifiers, id, GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref { registered.append(ref) } else { found[action] = .otherApp }
        }
        conflicts = found
    }

    /// While the user records a new shortcut in Settings.
    func suspend(_ on: Bool) {
        guard suspended != on else { return }
        suspended = on
        reload()
    }

    private func installHandler() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &id)
            // Escape during a capture is registered elsewhere, with its own signature.
            guard id.signature == HotkeyCenter.signature else { return OSStatus(eventNotHandledErr) }
            let index = Int(id.id)
            MainActor.assumeIsolated {
                guard AppAction.allCases.indices.contains(index) else { return }
                Coordinator.shared.run(AppAction.allCases[index])
            }
            return noErr
        }, 1, &spec, nil, &handler)
    }

    /// Shortcuts turned on in System Settings > Keyboard, such as Command-Shift-4.
    private static func systemShortcuts() -> Set<KeyCombo> {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr, let entries = list?.takeRetainedValue() as? [[String: Any]] else { return [] }
        return Set(entries.compactMap { entry in
            guard entry[kHISymbolicHotKeyEnabled as String] as? Bool == true,
                  let code = entry[kHISymbolicHotKeyCode as String] as? Int,
                  let bits = entry[kHISymbolicHotKeyModifiers as String] as? Int else { return nil }
            var modifiers: NSEvent.ModifierFlags = []
            if bits & cmdKey != 0 { modifiers.insert(.command) }
            if bits & optionKey != 0 { modifiers.insert(.option) }
            if bits & controlKey != 0 { modifiers.insert(.control) }
            if bits & shiftKey != 0 { modifiers.insert(.shift) }
            return KeyCombo(keyCode: code, modifiers: modifiers)
        })
    }
}
