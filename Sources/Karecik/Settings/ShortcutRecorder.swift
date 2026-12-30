import AppKit
import Carbon.HIToolbox
import Observation

/// Listens for the next key press on behalf of one action. Global shortcuts pause meanwhile.
@Observable
final class ShortcutRecorder {
    private(set) var action: AppAction?
    /// Modifiers held right now, shown while recording.
    private(set) var held: NSEvent.ModifierFlags = []
    private(set) var needsModifier = false
    @ObservationIgnored private var monitor: Any?
    @ObservationIgnored private var focusObserver: Any?

    func start(_ action: AppAction) {
        stop()
        self.action = action
        HotkeyCenter.shared.suspend(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            self?.handle(event)
            return event.type == .flagsChanged ? event : nil
        }
        focusObserver = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
    }

    func stop() {
        guard action != nil else { return }
        action = nil
        held = []
        needsModifier = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        if let focusObserver { NotificationCenter.default.removeObserver(focusObserver) }
        monitor = nil
        focusObserver = nil
        HotkeyCenter.shared.suspend(false)
    }

    private func handle(_ event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        guard event.type == .keyDown else { held = modifiers; return }
        guard let action else { return }
        let code = Int(event.keyCode)
        if modifiers.isEmpty, code == kVK_Escape { stop(); return }
        if modifiers.isEmpty, code == kVK_Delete || code == kVK_ForwardDelete {
            AppSettings.shared.hotkeys[action.rawValue] = nil
            stop(); return
        }
        let combo = KeyCombo(keyCode: code, modifiers: modifiers)
        guard combo.isUsable else { needsModifier = true; return }
        AppSettings.shared.hotkeys[action.rawValue] = combo
        stop()
    }
}
